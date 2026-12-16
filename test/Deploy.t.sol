// SPDX-License-Identifier: AGPL-3.0-or-later
pragma solidity 0.8.15;

import {Deploy, Vm, BondAggregator, BondFixedTermTeller, BondFixedTermSDA, Authority} from "../script/Deploy.s.sol";
import {BondFixedTermSDA as BondFixedTermSDAV1} from "bond-v1/BondFixedTermSDA.sol";
import {IBondSDA as ISDAV1, ERC20} from "bond-v1/interfaces/IBondSDA.sol";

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

    function testV1RejectsMainnet() public {
        vm.chainId(1);
        vm.expectRevert("V1.0 is Sepolia only");
        script.deployAuctioneerV1(1, address(this), aggregator, teller);
    }

    function testV1UsesSharedStackAndAbsoluteConclusion() public {
        aggregator.registerAuctioneer(auctioneer);
        (BondFixedTermSDAV1 v1, bytes memory data) =
            script.deployAuctioneerV1(block.chainid, address(this), aggregator, teller);
        require(keccak256(data) == keccak256(abi.encodeWithSignature("registerAuctioneer(address)", v1)));
        require(aggregator.auctioneers(0) == auctioneer);
        require(address(aggregator.auctioneers(1)) == address(v1));
        require(address(v1.getTeller()) == address(teller));

        ISDAV1.MarketParams memory params;
        params.payoutToken = ERC20(address(0x1111));
        params.quoteToken = ERC20(address(0x2222));
        vm.mockCall(address(params.payoutToken), abi.encodeWithSignature("decimals()"), abi.encode(18));
        vm.mockCall(address(params.quoteToken), abi.encodeWithSignature("decimals()"), abi.encode(18));
        params.capacity = 1000e18;
        params.formattedInitialPrice = 16e36;
        params.formattedMinimumPrice = 14e36;
        params.debtBuffer = 100000;
        params.vesting = 8 days;
        params.conclusion = uint48(block.timestamp + 26 hours);
        params.depositInterval = 4 hours;

        uint256 id = v1.createMarket(abi.encode(params));
        (,,, uint48 conclusion) = v1.terms(id);
        require(conclusion == params.conclusion && v1.isLive(id));
        require(address(aggregator.getAuctioneer(id)) == address(v1));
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
