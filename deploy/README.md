# Fixed-term bond deployments

The [Olympus deployment table](../README.md#olympus-deployments) lists
the deployed Sepolia contracts. Ethereum mainnet is pending. Never use
preview addresses in a governance batch.

Both Sepolia auctioneers are [registered](#register-sepolia-auctioneers). Use V1.0 for the current rollout.
The default `run` function deploys the full **V1.2** stack.

The [Ledger deployment command](#deploy-with-ledger-and-verify-on-etherscan)
automatically requests Etherscan verification. After mining,
[check the deployment](#check-the-mined-deployment) and
[verify on Sourcify](#verify-on-sourcify) before the [DAO Safe handoff](#dao-safe-handoff).

## Reproduce the build

Use Git and Foundry (tested with 1.9.0 and bundled Soldeer 0.12.1).
From the repository root run

```sh
forge soldeer install
forge build
forge test
```

[foundry.toml](../foundry.toml) pins each dependency by full Git revision.
Keep [soldeer.lock](../soldeer.lock) in Git alongside that configuration.
Soldeer installs into the ignored `dependencies/` directory. Solmate uses
the revision from the verified contracts. No submodule initialization or
olympus-v3 checkout is required.

Forge builds the checked-out `src/` with the default profile, solc
0.8.15+commit.e14f2714 and 100000 optimizer runs. This preserves the fork's
TransferHelper implementation used by LimitOrders. Source and remapping
differences change the IPFS metadata hash from these historical Arbitrum
references. The executable code of the three targets matches.

| Contract | Arbitrum source reference |
| --- | --- |
| BondAggregator | [0x007A66A2a13415DB3613C1a4dd1C942A285902d1](https://sourcify.dev/server/v2/contract/42161/0x007A66A2a13415DB3613C1a4dd1C942A285902d1?fields=all) |
| BondFixedTermTeller | [0x007F7735baF391e207E3aA380bb53c4Bd9a5Fed6](https://sourcify.dev/server/v2/contract/42161/0x007F7735baF391e207E3aA380bb53c4Bd9a5Fed6?fields=all) |
| BondFixedTermSDA | [0xF75DA09c8538b7AFe8B9D3adC1d626dA5D33467F](https://sourcify.dev/server/v2/contract/42161/0xF75DA09c8538b7AFe8B9D3adC1d626dA5D33467F?fields=all) |

## Configure the deployment

Use [Deploy.s.sol](../script/Deploy.s.sol) directly. Copy the
[template](../.env.example) once from the repository root.

```sh
cp -n .env.example .env
chmod 600 .env
```

In the Git-ignored `.env`, uncomment and fill in `ETH_RPC_URL`, the public
Ledger address `DEPLOYER` and `ETHERSCAN_API_KEY`. Set `LEDGER_INDEX` to
the corresponding account index. Keep signing keys on the Ledger.
The template defaults to Sepolia. When switching networks, update the
chain, Safe and endpoint together and clear any previous deployment values.

| CHAIN_ID | DAO_SAFE |
| --- | --- |
| 11155111 | 0x9766A436275D62138e65e715167cF850A5d1D8cf |
| 1 | 0x245cc372C84B3645Bf0Ffe6538620B04a217988B |

Load the file in each new shell and after edits. The shell expands
arguments such as `"$CHAIN_ID"` before Forge starts.

```sh
source .env
cast chain-id --rpc-url "$ETH_RPC_URL"
```

Confirm the returned chain ID equals `CHAIN_ID` before proceeding.

## Sepolia V1.0 auctioneer only

[BondFixedTermSDA V1.0](https://sepolia.etherscan.io/address/0x8f0D5B3bD97fd8411E8B646436B10d1d6ad82c6C#code)
was deployed at `0x8f0D5B3bD97fd8411E8B646436B10d1d6ad82c6C` in Sepolia block
[12,348,494](https://sepolia.etherscan.io/block/12348494).
The [deployment transaction](https://sepolia.etherscan.io/tx/0x114bfc3b25995dd0785441e6b34e92ce04b04034a325396a3cb0a440002c0085)
used 28,223,782 gas and cost 0.000853670170682488 ETH.
The [Foundry record](../broadcast/Deploy.s.sol/11155111/run-1797410795090.json) contains the single successful
receipt. The commands below are for reproducing the deployment only.

Use this path to test the [mainnet V1.0 auctioneer](https://etherscan.io/address/0x007F7A1cb838A872515c8ebd16bE4b14Ef43a222#code)
on Sepolia. Soldeer pins the historical Bond source at
`0e1305d7ab2330d3ea0314316d68a20a3b14777a`. The script rejects other
chains. It deploys one contract, reuses both shared addresses and leaves
the V1.2 auctioneer in place. To reproduce the original Sepolia V1.2
verification input, use the pre-V1.0 configuration at `f305587`. The
additional dependency changes the compiler remappings.

After installing dependencies, load your Sepolia environment. The examples
use `.env.sepolia` with the variables from the configuration section above.

```sh
source .env.sepolia
export AGGREGATOR=0xB801e93b6EDd128Cab823DAb75248f66b47C1Df4
export TELLER=0x62f4000464F93F71C03b47b960b45929c21b967D
forge script script/Deploy.s.sol:Deploy \
  --sig 'deployAuctioneerV1(uint256,address,address,address)' \
  "$CHAIN_ID" "$DAO_SAFE" "$AGGREGATOR" "$TELLER" \
  --rpc-url "$ETH_RPC_URL" --sender "$DEPLOYER"
```

Review one CREATE with constructor arguments Teller, Aggregator, Sepolia
DAO Safe and zero Authority. After approval, confirm the Ledger address
and sign the deployment.

```sh
forge script script/Deploy.s.sol:Deploy \
  --sig 'deployAuctioneerV1(uint256,address,address,address)' \
  "$CHAIN_ID" "$DAO_SAFE" "$AGGREGATOR" "$TELLER" \
  --rpc-url "$ETH_RPC_URL" --sender "$DEPLOYER" \
  --ledger --mnemonic-indexes "$LEDGER_INDEX" \
  --broadcast --slow --verify --verifier etherscan
```

Set `AUCTIONEER_V1` to the mined address in `.env.sepolia`. Keep
`AUCTIONEER` for V1.2. Run the checks before Safe registration. Both
versions share the same Solidity contract name, so use the full dependency
path for V1.0 verification.

```sh
source .env.sepolia
forge script script/Deploy.s.sol:Deploy \
  --sig 'check(uint256,address,address,address,address)' \
  "$CHAIN_ID" "$DAO_SAFE" "$AGGREGATOR" "$TELLER" "$AUCTIONEER_V1" \
  --rpc-url "$ETH_RPC_URL"
forge verify-contract "$AUCTIONEER_V1" \
  dependencies/bond-v1-0e1305d/src/BondFixedTermSDA.sol:BondFixedTermSDA \
  --chain 11155111 --verifier sourcify --watch
```

The existing V1.0 deployment is already registered.

**Before testing markets**, use a V1.0 launch payload with an absolute
`conclusion` timestamp. The V1.2 payload uses `start` and `duration`
and is incompatible. Allow at least 24 hours remaining at execution,
including time for signatures when choosing the end timestamp. A fresh
V1.0 deployment starts with a one-hour `defaultTuneAdjustment`. The mainnet
V1.0 value was six hours when checked. Compare settings before testing
tuning behaviour. Only the admin can change these defaults.

## V1.2 preview

```sh
forge script script/Deploy.s.sol:Deploy \
  --sig 'run(uint256,address)' "$CHAIN_ID" "$DAO_SAFE" \
  --rpc-url "$ETH_RPC_URL" --sender "$DEPLOYER"
```

To select a single contract, replace the entire `--sig` line in both
the preview and deployment commands with the corresponding arguments.

| Target | Signature and arguments |
| --- | --- |
| Aggregator | `--sig 'deployAggregator(uint256,address)' "$CHAIN_ID" "$DAO_SAFE"` |
| Teller | `--sig 'deployTeller(uint256,address,address)' "$CHAIN_ID" "$DAO_SAFE" "$AGGREGATOR"` |
| Auctioneer | `--sig 'deployAuctioneer(uint256,address,address,address)' "$CHAIN_ID" "$DAO_SAFE" "$AGGREGATOR" "$TELLER"` |

Supply verified dependency addresses for the chosen network. Review gas,
predicted addresses and CREATE transactions in
`broadcast/Deploy.s.sol/<chain-id>/dry-run/<function>-latest.json`.
The Safe owns all three contracts and receives protocol fees. Authority
is the zero address. The deployer receives no role.

| Order | Contract | Constructor arguments in order |
| --- | --- | --- |
| 1 | BondAggregator | DAO Safe, zero |
| 2 | BondFixedTermTeller | DAO Safe, aggregator, DAO Safe, zero |
| 3 | BondFixedTermSDA | teller, aggregator, DAO Safe, zero |

## Deploy with Ledger and verify on Etherscan

After approval, confirm `ETHERSCAN_API_KEY` is set, unlock the Ledger and open
the Ethereum app. Confirm the selected address matches `DEPLOYER`.
Keep the preview inputs unchanged. Preview again if the sender nonce
changes. Review each transaction on the device before signing.

```sh
forge script script/Deploy.s.sol:Deploy \
  --sig 'run(uint256,address)' "$CHAIN_ID" "$DAO_SAFE" \
  --rpc-url "$ETH_RPC_URL" --sender "$DEPLOYER" \
  --ledger --mnemonic-indexes "$LEDGER_INDEX" \
  --broadcast --slow --verify --verifier etherscan
```

The full run sends three CREATE transactions. Registration is simulated
locally and the script returns the calldata for the Safe.

`--broadcast` sends the transactions. `--verify --verifier etherscan`
then asks Forge to verify every newly deployed contract in the receipts
using `ETHERSCAN_API_KEY`. Check the verification result for each address.
Forge accepts one verifier per invocation, so Sourcify is a separate step.

If interrupted, inspect the receipts and deployer nonce before resuming.
If the transactions succeeded but verification failed, [retry verification
only](#retry-etherscan-verification). Do not repeat the deployment.

## Check the mined deployment

Read `broadcast/Deploy.s.sol/<chain-id>/<function>-latest.json`.
Confirm the chain, successful receipts and contract addresses with
`cast receipt` or a public explorer. Set `AGGREGATOR`, `TELLER` and
`AUCTIONEER` in `.env` to the mined addresses, add `TELLER_TX` and run
`source .env` again. Compare each creation transaction's
constructor arguments with the table above. In particular, confirm the
Teller's fee recipient and aggregator even when reusing an existing Teller.
These are internal immutables without public getters. With `TELLER_TX` set
to its creation transaction hash, check that the mined input ends with
the expected constructor arguments.

```sh
expected=$(cast abi-encode 'constructor(address,address,address,address)' \
  "$DAO_SAFE" "$AGGREGATOR" "$DAO_SAFE" 0x0000000000000000000000000000000000000000)
input=$(cast tx "$TELLER_TX" input --rpc-url "$ETH_RPC_URL")
[[ -n "$expected" && "$input" == *"${expected#0x}" ]]
```

Stop if the comparison fails.

Run the following against the target RPC before Safe registration.
Forge's deployment-time checks operate on simulated state. This separate
call checks the mined contracts without signing or broadcasting.

```sh
forge script script/Deploy.s.sol:Deploy \
  --sig 'check(uint256,address,address,address,address)' \
  "$CHAIN_ID" "$DAO_SAFE" "$AGGREGATOR" "$TELLER" "$AUCTIONEER" \
  --rpc-url "$ETH_RPC_URL"
```

This checks the chain, Safe code, owners, unset Authorities, zero Teller
protocol fee and both auctioneer links. It simulates registration as the
Safe and returns the calldata. An already registered auctioneer will revert.
This shared check validates wiring and permissions for either version.
Use the verified source to confirm the version. For partial deployments use `checkAggregator(uint256,address,address)` or
`checkTeller(uint256,address,address)` with chain ID, Safe and the contract
address respectively.

## Verify on Sourcify

Run the corresponding verification-only command for each new contract.
These calls require no Ledger or Sourcify API key.

```sh
forge verify-contract "$AGGREGATOR" src/BondAggregator.sol:BondAggregator \
  --chain "$CHAIN_ID" --verifier sourcify --watch
forge verify-contract "$TELLER" src/BondFixedTermTeller.sol:BondFixedTermTeller \
  --chain "$CHAIN_ID" --verifier sourcify --watch
forge verify-contract "$AUCTIONEER" src/BondFixedTermSDA.sol:BondFixedTermSDA \
  --chain "$CHAIN_ID" --verifier sourcify --watch
```

If Sourcify needs the creation hash, append `--creation-transaction-hash`
with that contract's transaction hash.
Constructor arguments set immutable addresses, so each explorer verifies
the actual deployment independently of the Arbitrum runtime hash.

### Retry Etherscan verification

Skip this step if Forge confirmed Etherscan verification during deployment.
Use the same source revision and build settings. Run only the command for
each affected address. These commands do not sign or broadcast transactions.

```sh
forge verify-contract "$AGGREGATOR" src/BondAggregator.sol:BondAggregator \
  --chain "$CHAIN_ID" --verifier etherscan --watch \
  --rpc-url "$ETH_RPC_URL" --guess-constructor-args
forge verify-contract "$TELLER" src/BondFixedTermTeller.sol:BondFixedTermTeller \
  --chain "$CHAIN_ID" --verifier etherscan --watch \
  --rpc-url "$ETH_RPC_URL" --guess-constructor-args
forge verify-contract "$AUCTIONEER" src/BondFixedTermSDA.sol:BondFixedTermSDA \
  --chain "$CHAIN_ID" --verifier etherscan --watch \
  --rpc-url "$ETH_RPC_URL" --guess-constructor-args
```

## Record a public deployment

After checking both explorers, commit the timestamped Foundry output
`broadcast/Deploy.s.sol/<chain-id>/<function>-<timestamp>.json` together
with the updated [Olympus table](../README.md#olympus-deployments).
Review the file for sensitive data and confirm the transaction hashes,
successful receipts, chain and addresses against the public explorer.
Keep one record per successful run. Exclude previews, local runs, cache
files, recovery locks and the duplicate `-latest.json`.

## Register Sepolia auctioneers

**Registration is complete.** The Sepolia Aggregator lists V1.0 at index 0
and V1.2 at index 1. Do not resubmit these batches. The previews simulate
registration and will revert on the current state because the Aggregator
rejects duplicate registrations.

To reproduce the original preview on a fork from before registration,
run this command from the repository root with `ETH_RPC_URL` set to the
fork endpoint.

```sh
forge script script/Deploy.s.sol:Deploy \
  --sig 'previewRegistration()' --rpc-url "$ETH_RPC_URL"
```

Forge reads the matching Safe Transaction Builder JSON, checks the chain,
Safe, recipient, value, calldata and contract wiring, and simulates each
call from the DAO Safe. It returns the expected calldata in order.
This is a local simulation. Do not add `--broadcast`.

| Selection | Forge signature | File to import |
| --- | --- | --- |
| V1.0 (default) | `previewRegistration()` | [register-sepolia.json](register-sepolia.json) |
| V1.2 only | `previewRegistrationV12()` | [register-sepolia-v12.json](register-sepolia-v12.json) |
| V1.0 then V1.2 | `previewBothRegistrations()` | [register-sepolia-both.json](register-sepolia-both.json) |

Use exactly one file. Check pending Safe proposals before signing.
If either auctioneer is already registered, the combined batch reverts.
Select only the missing version. Registration leaves tuning defaults,
market parameters and token allowances unchanged.

1. Open the Sepolia DAO Safe `0x9766A436275D62138e65e715167cF850A5d1D8cf`.
2. In Transaction Builder, import the matching JSON file from `deploy/`.
3. Compare every call with Forge's preview. Each sends zero ETH to the
   [shared Aggregator](https://sepolia.etherscan.io/address/0xB801e93b6EDd128Cab823DAb75248f66b47C1Df4#code)
   and calls `registerAuctioneer(address)`. For V1.0 the argument must be
   `0x8f0D5B3bD97fd8411E8B646436B10d1d6ad82c6C`.
4. Review the Safe nonce, simulate in Safe, then propose, collect signatures
   and execute through the Safe.

To confirm the current registry on Sepolia, run these read-only calls.

```sh
source .env.sepolia
cast call 0xB801e93b6EDd128Cab823DAb75248f66b47C1Df4 \
  'auctioneers(uint256)(address)' 0 --rpc-url "$ETH_RPC_URL"
cast call 0xB801e93b6EDd128Cab823DAb75248f66b47C1Df4 \
  'auctioneers(uint256)(address)' 1 --rpc-url "$ETH_RPC_URL"
```

## DAO Safe handoff

Registration is complete once the expected auctioneer appears on-chain.
Use the [deployment table](../README.md#olympus-deployments) to hand off
the shared Aggregator, Teller and selected auctioneer to the market operator.
The current rollout uses V1.0 on both chains. On mainnet, use the existing
Bond Protocol V1.0 stack. These registration files are for Sepolia only.

## Local rehearsal

In a separate terminal start Anvil with enough block gas for its latest
hardfork rules.

```sh
anvil --chain-id 11155111 --port 18545 --gas-limit 100000000
```

Run the following from the repository root. The subshell isolates the
local settings and writes rehearsal records under ignored `cache/`.
The one-byte stub satisfies the code check. This tests deployment and
simulates registration without exercising Safe execution or submitting
sources to public explorers.

```sh
(
  set -e
  export CHAIN_ID=11155111
  export DAO_SAFE=0x9766A436275D62138e65e715167cF850A5d1D8cf
  export ETH_RPC_URL=http://127.0.0.1:18545
  export DEPLOYER=0xf39fd6e51aad88f6f4ce6ab8827279cfffb92266
  export FOUNDRY_BROADCAST=cache/rehearsal/broadcast
  export FOUNDRY_CACHE_PATH=cache/rehearsal/cache
  cast rpc --rpc-url http://127.0.0.1:18545 anvil_setCode "$DAO_SAFE" 0x00
  forge script script/Deploy.s.sol:Deploy \
    --sig 'run(uint256,address)' "$CHAIN_ID" "$DAO_SAFE" \
    --rpc-url "$ETH_RPC_URL" --sender "$DEPLOYER"
  forge script script/Deploy.s.sol:Deploy \
    --sig 'run(uint256,address)' "$CHAIN_ID" "$DAO_SAFE" \
    --rpc-url http://127.0.0.1:18545 --sender "$DEPLOYER" --unlocked --broadcast --slow
)
```

Use the addresses printed by this local run with the check command above
and the same local RPC, chain ID and Safe. Keep local addresses out of
the public deployment table.
