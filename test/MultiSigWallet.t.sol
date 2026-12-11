// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test, console2} from "forge-std/Test.sol";
import {MultiSigWallet} from "../src/MultiSigWallet.sol";

contract MultiSigWalletTest is Test {
    MultiSigWallet public wallet;

    address public owner1 = makeAddr("owner1");
    address public owner2 = makeAddr("owner2");
    address public owner3 = makeAddr("owner3");
    address public nonOwner = makeAddr("nonOwner");
    address public recipient = makeAddr("recipient");

    uint256 public constant REQUIRED = 2;

    event Deposit(address indexed sender, uint256 amount, uint256 balance);
    event SubmitTransaction(
        address indexed owner,
        uint256 indexed txIndex,
        address indexed to,
        uint256 value,
        bytes data
    );
    event ConfirmTransaction(address indexed owner, uint256 indexed txIndex);
    event RevokeConfirmation(address indexed owner, uint256 indexed txIndex);
    event ExecuteTransaction(address indexed owner, uint256 indexed txIndex);

    function setUp() public {
        address[] memory owners = new address[](3);
        owners[0] = owner1;
        owners[1] = owner2;
        owners[2] = owner3;

        wallet = new MultiSigWallet(owners, REQUIRED);

        // Fund the wallet
        vm.deal(address(wallet), 10 ether);
    }

    // ============ Deployment Tests ============

    function test_Deployment() public view {
        address[] memory owners = wallet.getOwners();
        assertEq(owners.length, 3);
        assertTrue(wallet.isOwner(owner1));
        assertTrue(wallet.isOwner(owner2));
        assertTrue(wallet.isOwner(owner3));
        assertFalse(wallet.isOwner(nonOwner));
        assertEq(wallet.numConfirmationsRequired(), REQUIRED);
        assertEq(wallet.getTransactionCount(), 0);
        assertEq(address(wallet).balance, 10 ether);
    }

    function test_RevertWhen_NoOwners() public {
        address[] memory owners = new address[](0);
        vm.expectRevert(MultiSigWallet.MultiSigWallet__OwnersRequired.selector);
        new MultiSigWallet(owners, 1);
    }

    function test_RevertWhen_InvalidThresholdZero() public {
        address[] memory owners = new address[](2);
        owners[0] = owner1;
        owners[1] = owner2;
        vm.expectRevert(MultiSigWallet.MultiSigWallet__InvalidThreshold.selector);
        new MultiSigWallet(owners, 0);
    }

    function test_RevertWhen_ThresholdTooHigh() public {
        address[] memory owners = new address[](2);
        owners[0] = owner1;
        owners[1] = owner2;
        vm.expectRevert(MultiSigWallet.MultiSigWallet__InvalidThreshold.selector);
        new MultiSigWallet(owners, 3);
    }

    function test_RevertWhen_ZeroAddressOwner() public {
        address[] memory owners = new address[](2);
        owners[0] = owner1;
        owners[1] = address(0);
        vm.expectRevert(MultiSigWallet.MultiSigWallet__ZeroAddress.selector);
        new MultiSigWallet(owners, 1);
    }

    function test_RevertWhen_DuplicateOwner() public {
        address[] memory owners = new address[](2);
        owners[0] = owner1;
        owners[1] = owner1;
        vm.expectRevert(MultiSigWallet.MultiSigWallet__DuplicateOwner.selector);
        new MultiSigWallet(owners, 1);
    }

    // ============ Submit Transaction Tests ============

    function test_SubmitTransaction() public {
        vm.prank(owner1);
        vm.expectEmit(true, true, true, true);
        emit SubmitTransaction(owner1, 0, recipient, 1 ether, "");
        uint256 txIndex = wallet.submitTransaction(recipient, 1 ether, "");
        assertEq(txIndex, 0);
        assertEq(wallet.getTransactionCount(), 1);

        (address to, uint256 value, bytes memory data, bool executed, uint256 numConfirmations) =
            wallet.getTransaction(0);
        assertEq(to, recipient);
        assertEq(value, 1 ether);
        assertEq(data.length, 0);
        assertFalse(executed);
        assertEq(numConfirmations, 0);
    }

    function test_RevertWhen_NonOwnerSubmits() public {
        vm.prank(nonOwner);
        vm.expectRevert(MultiSigWallet.MultiSigWallet__NotOwner.selector);
        wallet.submitTransaction(recipient, 1 ether, "");
    }

    function test_RevertWhen_SubmitToZeroAddress() public {
        vm.prank(owner1);
        vm.expectRevert(MultiSigWallet.MultiSigWallet__ZeroAddress.selector);
        wallet.submitTransaction(address(0), 1 ether, "");
    }

    // ============ Confirmation Tests ============

    function test_ConfirmTransaction() public {
        vm.prank(owner1);
        wallet.submitTransaction(recipient, 1 ether, "");

        vm.prank(owner1);
        vm.expectEmit(true, true, false, false);
        emit ConfirmTransaction(owner1, 0);
        wallet.confirmTransaction(0);

        assertTrue(wallet.isTransactionConfirmed(0, owner1));
        (, , , , uint256 numConfirmations) = wallet.getTransaction(0);
        assertEq(numConfirmations, 1);
    }

    function test_RevertWhen_DuplicateConfirmation() public {
        vm.prank(owner1);
        wallet.submitTransaction(recipient, 1 ether, "");

        vm.prank(owner1);
        wallet.confirmTransaction(0);

        vm.prank(owner1);
        vm.expectRevert(MultiSigWallet.MultiSigWallet__AlreadyConfirmed.selector);
        wallet.confirmTransaction(0);
    }

    function test_RevertWhen_NonOwnerConfirms() public {
        vm.prank(owner1);
        wallet.submitTransaction(recipient, 1 ether, "");

        vm.prank(nonOwner);
        vm.expectRevert(MultiSigWallet.MultiSigWallet__NotOwner.selector);
        wallet.confirmTransaction(0);
    }

    function test_RevertWhen_ConfirmNonExistentTx() public {
        vm.prank(owner1);
        vm.expectRevert(MultiSigWallet.MultiSigWallet__TxDoesNotExist.selector);
        wallet.confirmTransaction(0);
    }

    // ============ Revocation Tests ============

    function test_RevokeConfirmation() public {
        vm.prank(owner1);
        wallet.submitTransaction(recipient, 1 ether, "");

        vm.prank(owner1);
        wallet.confirmTransaction(0);

        vm.prank(owner1);
        vm.expectEmit(true, true, false, false);
        emit RevokeConfirmation(owner1, 0);
        wallet.revokeConfirmation(0);

        assertFalse(wallet.isTransactionConfirmed(0, owner1));
        (, , , , uint256 numConfirmations) = wallet.getTransaction(0);
        assertEq(numConfirmations, 0);
    }

    function test_RevertWhen_RevokeWithoutConfirmation() public {
        vm.prank(owner1);
        wallet.submitTransaction(recipient, 1 ether, "");

        vm.prank(owner1);
        vm.expectRevert(MultiSigWallet.MultiSigWallet__NotConfirmed.selector);
        wallet.revokeConfirmation(0);
    }

    // ============ Execution Tests ============

    function test_ExecuteTransaction() public {
        uint256 amount = 1 ether;
        uint256 recipientBalBefore = recipient.balance;

        vm.prank(owner1);
        wallet.submitTransaction(recipient, amount, "");

        vm.prank(owner1);
        wallet.confirmTransaction(0);

        vm.prank(owner2);
        wallet.confirmTransaction(0);

        vm.prank(owner1);
        vm.expectEmit(true, true, false, false);
        emit ExecuteTransaction(owner1, 0);
        wallet.executeTransaction(0);

        (, , , bool executed, ) = wallet.getTransaction(0);
        assertTrue(executed);
        assertEq(recipient.balance, recipientBalBefore + amount);
        assertEq(address(wallet).balance, 9 ether);
    }

    function test_RevertWhen_ExecuteBeforeThreshold() public {
        vm.prank(owner1);
        wallet.submitTransaction(recipient, 1 ether, "");

        vm.prank(owner1);
        wallet.confirmTransaction(0); // only 1 of 2

        vm.prank(owner1);
        vm.expectRevert(MultiSigWallet.MultiSigWallet__CannotExecute.selector);
        wallet.executeTransaction(0);
    }

    function test_RevertWhen_ExecuteAlreadyExecuted() public {
        vm.prank(owner1);
        wallet.submitTransaction(recipient, 1 ether, "");

        vm.prank(owner1);
        wallet.confirmTransaction(0);
        vm.prank(owner2);
        wallet.confirmTransaction(0);

        vm.prank(owner1);
        wallet.executeTransaction(0);

        vm.prank(owner1);
        vm.expectRevert(MultiSigWallet.MultiSigWallet__AlreadyExecuted.selector);
        wallet.executeTransaction(0);
    }

    function test_RevertWhen_NonOwnerExecutes() public {
        vm.prank(owner1);
        wallet.submitTransaction(recipient, 1 ether, "");
        vm.prank(owner1);
        wallet.confirmTransaction(0);
        vm.prank(owner2);
        wallet.confirmTransaction(0);

        vm.prank(nonOwner);
        vm.expectRevert(MultiSigWallet.MultiSigWallet__NotOwner.selector);
        wallet.executeTransaction(0);
    }

    function test_ExecuteWithCalldata() public {
        // Deploy a simple target that records calls
        Target target = new Target();
        bytes memory data = abi.encodeWithSignature("setValue(uint256)", 42);

        vm.prank(owner1);
        wallet.submitTransaction(address(target), 0, data);

        vm.prank(owner1);
        wallet.confirmTransaction(0);
        vm.prank(owner2);
        wallet.confirmTransaction(0);

        vm.prank(owner3);
        wallet.executeTransaction(0);

        assertEq(target.value(), 42);
    }

    function test_RevertWhen_TxFails() public {
        // Target that always reverts
        RevertingTarget target = new RevertingTarget();

        vm.prank(owner1);
        wallet.submitTransaction(address(target), 0, "");

        vm.prank(owner1);
        wallet.confirmTransaction(0);
        vm.prank(owner2);
        wallet.confirmTransaction(0);

        vm.prank(owner1);
        vm.expectRevert(MultiSigWallet.MultiSigWallet__TxFailed.selector);
        wallet.executeTransaction(0);
    }

    // ============ Deposit Tests ============

    function test_ReceiveETH() public {
        vm.deal(nonOwner, 5 ether);
        vm.prank(nonOwner);
        vm.expectEmit(true, false, false, true);
        emit Deposit(nonOwner, 2 ether, 12 ether);
        (bool ok,) = address(wallet).call{value: 2 ether}("");
        assertTrue(ok);
        assertEq(address(wallet).balance, 12 ether);
    }

    // ============ Fuzz Tests ============

    function testFuzz_SubmitAndConfirm(uint256 value) public {
        value = bound(value, 0, address(wallet).balance);

        vm.prank(owner1);
        uint256 txIndex = wallet.submitTransaction(recipient, value, "");

        vm.prank(owner1);
        wallet.confirmTransaction(txIndex);

        vm.prank(owner2);
        wallet.confirmTransaction(txIndex);

        uint256 balBefore = recipient.balance;
        vm.prank(owner3);
        wallet.executeTransaction(txIndex);

        assertEq(recipient.balance, balBefore + value);
    }

    function testFuzz_MultipleOwnersConfirm(uint8 confCount) public {
        confCount = uint8(bound(confCount, 1, 3));

        // Redeploy with matching threshold
        address[] memory owners = new address[](3);
        owners[0] = owner1;
        owners[1] = owner2;
        owners[2] = owner3;
        MultiSigWallet w = new MultiSigWallet(owners, confCount);
        vm.deal(address(w), 5 ether);

        vm.prank(owner1);
        w.submitTransaction(recipient, 1 ether, "");

        if (confCount >= 1) {
            vm.prank(owner1);
            w.confirmTransaction(0);
        }
        if (confCount >= 2) {
            vm.prank(owner2);
            w.confirmTransaction(0);
        }
        if (confCount >= 3) {
            vm.prank(owner3);
            w.confirmTransaction(0);
        }

        vm.prank(owner1);
        w.executeTransaction(0);

        (, , , bool executed, ) = w.getTransaction(0);
        assertTrue(executed);
    }

    // ============ Invariant-style / Edge Tests ============

    function test_CannotConfirmAfterExecute() public {
        vm.prank(owner1);
        wallet.submitTransaction(recipient, 1 ether, "");
        vm.prank(owner1);
        wallet.confirmTransaction(0);
        vm.prank(owner2);
        wallet.confirmTransaction(0);
        vm.prank(owner1);
        wallet.executeTransaction(0);

        vm.prank(owner3);
        vm.expectRevert(MultiSigWallet.MultiSigWallet__AlreadyExecuted.selector);
        wallet.confirmTransaction(0);
    }

    function test_FullLifecycleWithRevoke() public {
        vm.prank(owner1);
        wallet.submitTransaction(recipient, 1 ether, "");

        vm.prank(owner1);
        wallet.confirmTransaction(0);
        vm.prank(owner2);
        wallet.confirmTransaction(0);

        // owner2 changes mind
        vm.prank(owner2);
        wallet.revokeConfirmation(0);

        // Now only 1 confirmation
        vm.prank(owner1);
        vm.expectRevert(MultiSigWallet.MultiSigWallet__CannotExecute.selector);
        wallet.executeTransaction(0);

        // owner3 confirms instead
        vm.prank(owner3);
        wallet.confirmTransaction(0);

        vm.prank(owner1);
        wallet.executeTransaction(0);

        (, , , bool executed, ) = wallet.getTransaction(0);
        assertTrue(executed);
    }
}

// Helper contracts for testing
contract Target {
    uint256 public value;
    function setValue(uint256 _v) external {
        value = _v;
    }
}

contract RevertingTarget {
    receive() external payable {
        revert("always fails");
    }
    fallback() external payable {
        revert("always fails");
    }
}
