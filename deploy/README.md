# Fixed-term V1.2 deployment

Both Olympus deployments are pending. The addresses below identify source
references or DAO Safes. Never use preview addresses in a governance batch.

## Reproduce the build

Use a full Git checkout, curl, Python 3.10+ (tested with 3.13.18) and Foundry
1.9.0 (forge, cast and anvil, build 6056c5845d34205a83cf7108042adb137325c9df).
Run from the repository root.

```sh
python3 deploy/stack.py build
```

The helper extracts only the required Bond source files from
`d08e7da3c4971383d68f4180503b680ff50a8975` with Git. Fetch that revision first
if using a shallow checkout. This includes the V1.2 market start decay fix
and preserves the historical TransferHelper. The working tree retains the
later safeApprove implementation used by LimitOrders.

The helper downloads three SHA-256 checked Solmate files from
`5d14be0ec5fc50e0ddcc6557945c30c933334d86`. This differs from the historical
gitlink. Neither submodule initialization nor olympus-v3 is required.
Forge installs solc 0.8.15+commit.e14f2714 on first use. The helper copies
the [root configuration](../foundry.toml) into `out/fixed-term` so that
source paths match the original build. Build, deployment and verification
use the repository's default Foundry profile with 100000 optimizer runs.
The default remappings produce a different IPFS metadata hash from the
historical Arbitrum builds below. The executable code is identical.

| Contract | Arbitrum source reference |
| --- | --- |
| BondAggregator | [0x007A66A2a13415DB3613C1a4dd1C942A285902d1](https://sourcify.dev/server/v2/contract/42161/0x007A66A2a13415DB3613C1a4dd1C942A285902d1?fields=all) |
| BondFixedTermTeller | [0x007F7735baF391e207E3aA380bb53c4Bd9a5Fed6](https://sourcify.dev/server/v2/contract/42161/0x007F7735baF391e207E3aA380bb53c4Bd9a5Fed6?fields=all) |
| BondFixedTermSDA | [0xF75DA09c8538b7AFe8B9D3adC1d626dA5D33467F](https://sourcify.dev/server/v2/contract/42161/0xF75DA09c8538b7AFe8B9D3adC1d626dA5D33467F?fields=all) |

## Select contracts

Run [stack.py](stack.py) from the repository root. It builds the pinned
sources and calls [Deploy.s.sol](Deploy.s.sol). Use the same target for
preview, deployment and verification. No arguments file is needed.

| Target | Foundry function | Additional exported inputs |
| --- | --- | --- |
| `stack` (default) | `run` | None |
| `aggregator` | `deployAggregator` | None |
| `teller` | `deployTeller` | `AGGREGATOR` |
| `auctioneer` | `deployAuctioneer` | `AGGREGATOR`, `TELLER` |

Individual calls deploy only the selected contract. Use verified addresses
on the same chain for dependencies. When reusing a Teller, confirm its
original constructor used this aggregator and Safe. Both fields are
internal immutables without public getters.

## Configure and preview

Choose one row. Set `ETH_RPC_URL` to that network's endpoint and `DEPLOYER`
to the funded signing address. Confirm the DAO Safe address independently.
The script checks the chain ID and presence of code at the Safe address.

| CHAIN_ID | DAO_SAFE |
| --- | --- |
| 11155111 | 0x9766A436275D62138e65e715167cF850A5d1D8cf |
| 1 | 0x245cc372C84B3645Bf0Ffe6538620B04a217988B |

For example, after exporting `ETH_RPC_URL` and `DEPLOYER`, preview Sepolia.

```sh
export CHAIN_ID=11155111
export DAO_SAFE=0x9766A436275D62138e65e715167cF850A5d1D8cf
python3 deploy/stack.py preview stack
```

Review gas, predicted addresses and the CREATE transactions in
`out/fixed-term/broadcast/Deploy.s.sol/<chain-id>/dry-run/<function>-latest.json`.
The same Safe supplies every guardian (Solmate owner) and the Teller fee
recipient. Authority is the zero address throughout.

| Order | Contract | Constructor arguments in order |
| --- | --- | --- |
| 1 | BondAggregator | DAO Safe, zero |
| 2 | BondFixedTermTeller | DAO Safe, aggregator, DAO Safe, zero |
| 3 | BondFixedTermSDA | teller, aggregator, DAO Safe, zero |

The deployer receives no role. When deploying the auctioneer, the script
also returns the encoded Safe call. Registration remains a separate action.

## Deploy and verify

After approval, export `ACCOUNT` (Foundry keystore name for `DEPLOYER`)
and `ETHERSCAN_API_KEY`. Keep the preview inputs and target unchanged.
Preview again if the deployer nonce changes.

```sh
python3 deploy/stack.py deploy stack
```

This broadcasts the selected deployments sequentially, checks the mined
results and runs `forge verify-contract --watch` with both Etherscan and
Sourcify for each new contract. Etherscan receives the encoded constructor
arguments and Sourcify receives the creation transaction hash. A verification
failure leaves the deployment in place and causes a nonzero exit.

Save `out/fixed-term/broadcast/Deploy.s.sol/<chain-id>/<function>-latest.json`
securely before cleaning or repeating a deployment. Keep the sensitive
cache private. If interrupted, inspect receipts and the deployer nonce
before resuming. Once all transactions have mined, retry both verification
services without deploying again.

```sh
python3 deploy/stack.py verify stack
```

For read-only checks without submitting sources, run the following before
Safe registration.

```sh
python3 deploy/stack.py check stack
```

The checks use receipts and constructor arguments for each new contract,
read owner and Authority, confirm a zero Teller protocol fee, and check
the SDA's aggregator and Teller getters. For an SDA deployment they also
compare registration calldata and simulate the call from the Safe with
`eth_call`. An already registered SDA will revert.

Etherscan and Sourcify verify sources against each deployment. Constructor
arguments set immutable addresses in deployed code, so the operational
checks do not require a runtime hash match against Arbitrum. Confirm both
explorer results before recording addresses in the Olympus deployment table.

## DAO Safe handoff

In olympus-v3 record the verified addresses for this chain under
`external.olympus-bonds` using the following mapping.

| Script return | Environment key |
| --- | --- |
| aggregator | BondAggregator |
| teller | BondFixedTermTeller |
| auctioneer | BondFixedTermAuctioneer |

Use `ReserveBondMarketBatch_registerAuctioneer.json` with `sendActions`
and `registerAuctioneer` using those keys or the raw verified addresses.
Compare the batch preview with the check output. The DAO Safe calls the
aggregator with zero ETH and `registerAuctioneer(address)` targeting the
SDA. Confirm registration before using `ReserveBondMarketBatch.json` with
`launchMarket`. The existing `closeMarket` template also targets V1.2.

## Local rehearsal

Use a disposable checkout or archive any previous broadcast records first.
In a separate terminal start an empty node with enough block gas for
Anvil's latest hardfork rules.

```sh
anvil --chain-id 11155111 --port 18545 --gas-limit 100000000
```

Use the Sepolia inputs above and set the following in the deployment shell.
The one-byte stub only satisfies the code check. This rehearsal exercises
contract wiring and simulates the caller without testing Safe execution.

```sh
export ETH_RPC_URL=http://127.0.0.1:18545
export DEPLOYER=0xf39fd6e51aad88f6f4ce6ab8827279cfffb92266
cast rpc --rpc-url http://127.0.0.1:18545 anvil_setCode "$DAO_SAFE" 0x00
```

Run the following from the repository root with the local node running.
This bypasses public verification for the rehearsal.

```sh
python3 deploy/stack.py preview stack
(
  cd out/fixed-term || exit 1
  forge script script/Deploy.s.sol:Deploy \
    --sig 'run(uint256,address)' "$CHAIN_ID" "$DAO_SAFE" \
    --rpc-url http://127.0.0.1:18545 --sender "$DEPLOYER" --unlocked --broadcast --slow
)
python3 deploy/stack.py check stack
```
