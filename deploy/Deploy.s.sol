// SPDX-License-Identifier: AGPL-3.0-or-later
pragma solidity 0.8.15;

import {BondAggregator, Authority} from "../src/BondAggregator.sol";
import {BondFixedTermTeller} from "../src/BondFixedTermTeller.sol";
import {BondFixedTermSDA} from "../src/BondFixedTermSDA.sol";

interface Vm {
    function broadcast() external;
}

contract Deploy {
    Vm constant vm = Vm(address(uint160(uint256(keccak256("hevm cheat code")))));
    Authority constant NONE = Authority(address(0));

    modifier validate(uint256 chainId, address daoSafe) {
        require(chainId == block.chainid && (chainId == 1 || chainId == 11155111), "wrong chain");
        require(daoSafe.code.length > 0, "expected a deployed Safe");
        _;
    }

    function run(uint256 chainId, address daoSafe)
        external
        returns (
            BondAggregator aggregator,
            BondFixedTermTeller teller,
            BondFixedTermSDA auctioneer,
            bytes memory registerAuctioneer
        )
    {
        aggregator = deployAggregator(chainId, daoSafe);
        teller = deployTeller(chainId, daoSafe, aggregator);
        (auctioneer, registerAuctioneer) = deployAuctioneer(chainId, daoSafe, aggregator, teller);
    }

    function deployAggregator(uint256 chainId, address daoSafe)
        public
        validate(chainId, daoSafe)
        returns (BondAggregator aggregator)
    {
        vm.broadcast();
        aggregator = new BondAggregator(daoSafe, NONE);
    }

    function deployTeller(uint256 chainId, address daoSafe, BondAggregator aggregator)
        public
        validate(chainId, daoSafe)
        returns (BondFixedTermTeller teller)
    {
        require(aggregator.owner() == daoSafe && aggregator.authority() == NONE, "wrong aggregator admin");
        vm.broadcast();
        teller = new BondFixedTermTeller(daoSafe, aggregator, daoSafe, NONE);
    }

    function deployAuctioneer(uint256 chainId, address daoSafe, BondAggregator aggregator, BondFixedTermTeller teller)
        public
        validate(chainId, daoSafe)
        returns (BondFixedTermSDA auctioneer, bytes memory registerAuctioneer)
    {
        require(aggregator.owner() == daoSafe && aggregator.authority() == NONE, "wrong aggregator admin");
        require(teller.owner() == daoSafe && teller.authority() == NONE, "wrong teller admin");
        vm.broadcast();
        auctioneer = new BondFixedTermSDA(teller, aggregator, daoSafe, NONE);
        registerAuctioneer = abi.encodeCall(aggregator.registerAuctioneer, (auctioneer));
    }
}
