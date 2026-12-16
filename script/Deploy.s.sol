// SPDX-License-Identifier: AGPL-3.0-or-later
pragma solidity 0.8.15;

import {BondAggregator, Authority} from "../src/BondAggregator.sol";
import {BondFixedTermTeller} from "../src/BondFixedTermTeller.sol";
import {BondFixedTermSDA} from "../src/BondFixedTermSDA.sol";
import {IBondAuctioneer} from "../src/interfaces/IBondAuctioneer.sol";
import {Auth} from "solmate/auth/Auth.sol";
import {
    BondFixedTermSDA as BondFixedTermSDAV1,
    IBondAggregator as IAggregatorV1,
    IBondTeller as ITellerV1
} from "bond-v1/BondFixedTermSDA.sol";
import {Vm} from "forge-std/Vm.sol";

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
        checkAggregator(chainId, daoSafe, aggregator);
    }

    function deployTeller(uint256 chainId, address daoSafe, BondAggregator aggregator)
        public
        returns (BondFixedTermTeller teller)
    {
        checkAggregator(chainId, daoSafe, aggregator);
        vm.broadcast();
        teller = new BondFixedTermTeller(daoSafe, aggregator, daoSafe, NONE);
        checkTeller(chainId, daoSafe, teller);
    }

    function deployAuctioneer(uint256 chainId, address daoSafe, BondAggregator aggregator, BondFixedTermTeller teller)
        public
        returns (BondFixedTermSDA auctioneer, bytes memory registerAuctioneer)
    {
        checkAggregator(chainId, daoSafe, aggregator);
        checkTeller(chainId, daoSafe, teller);
        vm.broadcast();
        auctioneer = new BondFixedTermSDA(teller, aggregator, daoSafe, NONE);
        registerAuctioneer = check(chainId, daoSafe, aggregator, teller, auctioneer);
    }

    /// @notice Deploy only the historical V1.0 auctioneer for Sepolia testing.
    function deployAuctioneerV1(uint256 chainId, address daoSafe, BondAggregator aggregator, BondFixedTermTeller teller)
        external
        returns (BondFixedTermSDAV1 auctioneer, bytes memory registerAuctioneer)
    {
        require(block.chainid == 11155111, "V1.0 is Sepolia only");
        checkAggregator(chainId, daoSafe, aggregator);
        checkTeller(chainId, daoSafe, teller);
        vm.broadcast();
        auctioneer =
            new BondFixedTermSDAV1(ITellerV1(address(teller)), IAggregatorV1(address(aggregator)), daoSafe, NONE);
        registerAuctioneer = check(chainId, daoSafe, aggregator, teller, IBondAuctioneer(address(auctioneer)));
    }

    function checkAggregator(uint256 chainId, address daoSafe, BondAggregator aggregator)
        public
        view
        validate(chainId, daoSafe)
    {
        require(aggregator.owner() == daoSafe && aggregator.authority() == NONE, "wrong aggregator admin");
    }

    function checkTeller(uint256 chainId, address daoSafe, BondFixedTermTeller teller)
        public
        view
        validate(chainId, daoSafe)
    {
        require(teller.owner() == daoSafe && teller.authority() == NONE, "wrong teller admin");
        require(teller.protocolFee() == 0, "expected zero protocol fee");
    }

    function check(
        uint256 chainId,
        address daoSafe,
        BondAggregator aggregator,
        BondFixedTermTeller teller,
        IBondAuctioneer auctioneer
    ) public returns (bytes memory registerAuctioneer) {
        checkAggregator(chainId, daoSafe, aggregator);
        checkTeller(chainId, daoSafe, teller);
        Auth admin = Auth(address(auctioneer));
        require(admin.owner() == daoSafe && admin.authority() == NONE, "wrong auctioneer admin");
        require(auctioneer.getAggregator() == aggregator, "wrong aggregator");
        require(auctioneer.getTeller() == teller, "wrong teller");

        registerAuctioneer = abi.encodeCall(aggregator.registerAuctioneer, (auctioneer));
        // vm.broadcast() covers only the preceding CREATE. Simulate the Safe call locally.
        vm.prank(daoSafe);
        aggregator.registerAuctioneer(auctioneer);
    }
}
