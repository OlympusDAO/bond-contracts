# SPDX-License-Identifier: AGPL-3.0-or-later
"""Build, preview, deploy or verify the fixed-term V1.2 contracts."""

import argparse
import hashlib
import json
import os
from pathlib import Path
import shutil
import subprocess

HERE = Path(__file__).resolve().parent
ROOT = HERE.parent
BUILD = ROOT / "out/fixed-term"
BOND = "d08e7da3c4971383d68f4180503b680ff50a8975"
SOLMATE = "5d14be0ec5fc50e0ddcc6557945c30c933334d86"

BOND_FILES = (
    "src/BondAggregator.sol",
    "src/BondFixedTermSDA.sol",
    "src/BondFixedTermTeller.sol",
    "src/bases/BondBaseSDA.sol",
    "src/bases/BondBaseTeller.sol",
    "src/interfaces/IBondAggregator.sol",
    "src/interfaces/IBondAuctioneer.sol",
    "src/interfaces/IBondCallback.sol",
    "src/interfaces/IBondFixedTermTeller.sol",
    "src/interfaces/IBondSDA.sol",
    "src/interfaces/IBondTeller.sol",
    "src/lib/ERC1155.sol",
    "src/lib/FullMath.sol",
    "src/lib/TransferHelper.sol",
)
SOLMATE_FILES = {
    "src/auth/Auth.sol": "c12dccda8ecc20a13d75bc2e99a5887a568c57bd230912ae14dab9f8ce6717ae",
    "src/tokens/ERC20.sol": "aa2eaadb38abef5199cf4ae1d43b1de36364082580146d2b9b4e28124b71f23a",
    "src/utils/ReentrancyGuard.sol": "814fdb2106b46b70178d0b2aeb86f89c563b86d5924a327ad2d1a7cf8c05cf0b",
}


def build():
    for path in BOND_FILES:
        content = subprocess.check_output(["git", "show", f"{BOND}:{path}"], cwd=ROOT)
        target = BUILD / path
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_bytes(content)

    for path, digest in SOLMATE_FILES.items():
        target = BUILD / "lib/solmate" / path
        if target.exists() and hashlib.sha256(target.read_bytes()).hexdigest() == digest:
            continue
        url = f"https://raw.githubusercontent.com/transmissions11/solmate/{SOLMATE}/{path}"
        content = subprocess.check_output(["curl", "-fsSL", url])
        if hashlib.sha256(content).hexdigest() != digest:
            raise SystemExit(f"Solmate checksum mismatch: {path}")
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_bytes(content)

    (BUILD / "script").mkdir(exist_ok=True)
    shutil.copyfile(HERE / "Deploy.s.sol", BUILD / "script/Deploy.s.sol")
    shutil.copyfile(ROOT / "foundry.toml", BUILD / "foundry.toml")
    subprocess.run(["forge", "build", "--no-lint"], cwd=BUILD, check=True)


def cast(*args):
    return subprocess.check_output(["cast", *args], text=True).strip()


TARGETS = {
    "stack": ("run", []),
    "aggregator": ("deployAggregator", []),
    "teller": ("deployTeller", ["AGGREGATOR"]),
    "auctioneer": ("deployAuctioneer", ["AGGREGATOR", "TELLER"]),
}


def check_admin(address, safe):
    if cast("call", address, "owner()(address)").lower() != safe:
        raise SystemExit(f"{address}: unexpected owner")
    if int(cast("call", address, "authority()(address)"), 16):
        raise SystemExit(f"{address}: unexpected Authority")


def check_fee(teller):
    if cast("call", teller, "protocolFee()(uint48)") != "0":
        raise SystemExit("Expected zero protocol fee")


def check(chain, safe, target, method, dependencies, verify):
    path = BUILD / f"broadcast/Deploy.s.sol/{chain}/{method}-latest.json"
    record = json.loads(path.read_text())
    result = {key: item["value"].lower() for key, item in record["returns"].items()}
    aggregator = result.get("aggregator", dependencies.get("AGGREGATOR"))
    teller = result.get("teller", dependencies.get("TELLER"))
    zero = "0x" + "00" * 20
    constructors = {
        "aggregator": ("BondAggregator", [safe, zero]),
        "teller": ("BondFixedTermTeller", [safe, aggregator, safe, zero]),
        "auctioneer": ("BondFixedTermSDA", [teller, aggregator, safe, zero]),
    }
    selected = list(constructors) if target == "stack" else [target]
    failures = []
    for tx, key in zip(record["transactions"], selected, strict=True):
        name, args = constructors[key]
        address = result[key]
        receipt = json.loads(cast("rpc", "eth_getTransactionReceipt", tx["hash"]))
        if not receipt or receipt["status"] != "0x1" or receipt["contractAddress"].lower() != address:
            raise SystemExit(f"{name}: missing or incorrect deployment receipt")

        # Each constructor uses only addresses. Check the mined arguments,
        # including the Teller's private fee recipient and aggregator.
        data = bytes.fromhex(cast("tx", tx["hash"], "input")[2:])
        suffix = b"".join(bytes.fromhex(arg[2:]).rjust(32, b"\0") for arg in args)
        if not data.endswith(suffix):
            raise SystemExit(f"{name}: unexpected constructor arguments")
        check_admin(address, safe)
        if key == "teller":
            check_fee(address)
        if key == "auctioneer":
            if cast("call", address, "getAggregator()(address)").lower() != aggregator:
                raise SystemExit("Unexpected auctioneer aggregator")
            if cast("call", address, "getTeller()(address)").lower() != teller:
                raise SystemExit("Unexpected auctioneer teller")
        print(name, address)
        if verify:
            for provider, flags in (
                ("etherscan", ["--constructor-args", "0x" + suffix.hex()]),
                ("sourcify", ["--creation-transaction-hash", tx["hash"]]),
            ):
                command = [
                    "forge", "verify-contract", address, f"src/{name}.sol:{name}",
                    "--chain", chain, "--watch",
                    "--verifier", provider, *flags,
                ]
                if subprocess.run(command, cwd=BUILD).returncode:
                    failures.append(f"{name} on {provider}")

    if "auctioneer" in selected:
        calldata = cast("calldata", "registerAuctioneer(address)", result["auctioneer"])
        if calldata != result["registerAuctioneer"]:
            raise SystemExit("Unexpected registration calldata")
        cast("call", aggregator, "--from", safe, "--data", calldata)
        print(f"Safe call simulated: to={aggregator} value=0 data={calldata}")
    if failures:
        raise SystemExit("Verification failed: " + ", ".join(failures))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("action", choices=["build", "preview", "deploy", "check", "verify"])
    parser.add_argument("target", nargs="?", choices=TARGETS, default="stack")
    args = parser.parse_args()
    build()
    if args.action == "build":
        return

    method, inputs = TARGETS[args.target]
    required = ["CHAIN_ID", "DAO_SAFE", "ETH_RPC_URL", *inputs]
    if args.action in ("preview", "deploy"):
        required.append("DEPLOYER")
    if args.action in ("deploy", "verify"):
        required.append("ETHERSCAN_API_KEY")
    if args.action == "deploy":
        required.append("ACCOUNT")
    for key in required:
        if not os.getenv(key):
            parser.error(f"Set {key}")

    chain = os.environ["CHAIN_ID"]
    safe = os.environ["DAO_SAFE"].lower()
    if chain not in ("1", "11155111") or cast("chain-id") != chain:
        raise SystemExit("Wrong RPC chain")
    dependencies = {key: os.environ[key].lower() for key in inputs}
    for address in dependencies.values():
        check_admin(address, safe)
    if "TELLER" in dependencies:
        check_fee(dependencies["TELLER"])

    if args.action in ("preview", "deploy"):
        signature = method + "(uint256,address" + ",address" * len(inputs) + ")"
        command = [
            "forge", "script", "script/Deploy.s.sol:Deploy",
            "--sig", signature, chain, safe, *dependencies.values(), "--sender", os.environ["DEPLOYER"],
            "--rpc-url", os.environ["ETH_RPC_URL"],
        ]
        if args.action == "deploy":
            command.extend(["--account", os.environ["ACCOUNT"], "--broadcast", "--slow"])
        if subprocess.run(command, cwd=BUILD).returncode:
            raise SystemExit("Foundry script failed. Inspect receipts before retrying.")
        if args.action == "preview":
            return

    check(chain, safe, args.target, method, dependencies, args.action != "check")


if __name__ == "__main__":
    main()
