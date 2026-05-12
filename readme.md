# CoW Swap ERC-20 Flow

Smart contract that lets any address create CoW Protocol orders for ERC-20 → ERC-20 swaps entirely onchain. The ERC-20 analogue of [`CoWSwapEthFlow`](https://github.com/cowprotocol/ethflowcontract); the contract owns and signs the order via EIP-1271.

See `docs/superpowers/specs/2026-05-12-erc20-flow-design.md` for the full design.

## Build & test

```sh
forge build
forge test -vv
```
