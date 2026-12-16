// SPDX-License-Identifier: AGPL-3.0-or-later
pragma solidity 0.8.15;

import {Deploy, Vm, BondAggregator, BondFixedTermTeller, BondFixedTermSDA, Authority} from "../script/Deploy.s.sol";

contract DeployTest {
    Vm constant vm = Vm(address(uint160(uint256(keccak256("hevm cheat code")))));
    Deploy script;
    BondAggregator aggregator;
    BondFixedTermTeller teller;
    BondFixedTermSDA auctioneer;

    function setUp() public {
        vm.chainId(11155111);
        script = new Deploy();
        aggregator = new BondAggregator(address(this), Authority(address(0)));
        teller = new BondFixedTermTeller(address(this), aggregator, address(this), Authority(address(0)));
        auctioneer = new BondFixedTermSDA(teller, aggregator, address(this), Authority(address(0)));
    }

    function testRegistrationPreview() public {
        bytes memory data = script.check(block.chainid, address(this), aggregator, teller, auctioneer);
        require(keccak256(data) == keccak256(abi.encodeWithSignature("registerAuctioneer(address)", auctioneer)));
        require(aggregator.auctioneers(0) == auctioneer);
    }

    function testRejectsWrongChain() public {
        vm.expectRevert("wrong chain");
        script.check(1, address(this), aggregator, teller, auctioneer);
    }

    function testRejectsProtocolFee() public {
        teller.setProtocolFee(1);
        vm.expectRevert("expected zero protocol fee");
        script.check(block.chainid, address(this), aggregator, teller, auctioneer);
    }

    function testRejectsWrongOwner() public {
        aggregator.setOwner(address(1));
        vm.expectRevert("wrong aggregator admin");
        script.check(block.chainid, address(this), aggregator, teller, auctioneer);
    }

    function testRejectsAuthority() public {
        auctioneer.setAuthority(Authority(address(1)));
        vm.expectRevert("wrong auctioneer admin");
        script.check(block.chainid, address(this), aggregator, teller, auctioneer);
    }

    function testRejectsWrongTeller() public {
        BondFixedTermTeller other =
            new BondFixedTermTeller(address(this), aggregator, address(this), Authority(address(0)));
        vm.expectRevert("wrong teller");
        script.check(block.chainid, address(this), aggregator, other, auctioneer);
    }

    function testRejectsExistingRegistration() public {
        aggregator.registerAuctioneer(auctioneer);
        vm.expectRevert(abi.encodeWithSelector(BondAggregator.Aggregator_AlreadyRegistered.selector, auctioneer));
        script.check(block.chainid, address(this), aggregator, teller, auctioneer);
    }
}
