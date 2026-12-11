// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";

/**
 * @title MultiSigWallet
 * @notice A secure multi-signature wallet requiring a configurable number of confirmations
 *         before executing transactions (ETH transfers or arbitrary contract calls).
 * @dev Owners can submit, confirm, revoke, and execute transactions.
 *      Uses OpenZeppelin ReentrancyGuard for execute protection.
 */
contract MultiSigWallet is ReentrancyGuard {
    // ============ Custom Errors ============
    error MultiSigWallet__OwnersRequired();
    error MultiSigWallet__InvalidThreshold();
    error MultiSigWallet__InvalidOwner();
    error MultiSigWallet__DuplicateOwner();
    error MultiSigWallet__NotOwner();
    error MultiSigWallet__TxDoesNotExist();
    error MultiSigWallet__AlreadyConfirmed();
    error MultiSigWallet__NotConfirmed();
    error MultiSigWallet__AlreadyExecuted();
    error MultiSigWallet__CannotExecute();
    error MultiSigWallet__TxFailed();
    error MultiSigWallet__ZeroAddress();

    // ============ Events ============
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
    event OwnerAddition(address indexed owner);
    event OwnerRemoval(address indexed owner);
    event RequirementChange(uint256 required);

    // ============ Structs ============
    struct Transaction {
        address to;
        uint256 value;
        bytes data;
        bool executed;
        uint256 numConfirmations;
    }

    // ============ State Variables ============
    address[] public owners;
    mapping(address => bool) public isOwner;
    uint256 public numConfirmationsRequired;

    // txIndex => Transaction
    Transaction[] public transactions;

    // txIndex => owner => confirmed
    mapping(uint256 => mapping(address => bool)) public isConfirmed;

    // ============ Modifiers ============
    modifier onlyOwner() {
        if (!isOwner[msg.sender]) revert MultiSigWallet__NotOwner();
        _;
    }

    modifier txExists(uint256 _txIndex) {
        if (_txIndex >= transactions.length) revert MultiSigWallet__TxDoesNotExist();
        _;
    }

    modifier notExecuted(uint256 _txIndex) {
        if (transactions[_txIndex].executed) revert MultiSigWallet__AlreadyExecuted();
        _;
    }

    modifier notConfirmed(uint256 _txIndex) {
        if (isConfirmed[_txIndex][msg.sender]) revert MultiSigWallet__AlreadyConfirmed();
        _;
    }

    // ============ Constructor ============
    /**
     * @param _owners Array of initial owner addresses.
     * @param _numConfirmationsRequired Number of confirmations required to execute a tx.
     */
    constructor(address[] memory _owners, uint256 _numConfirmationsRequired) {
        if (_owners.length == 0) revert MultiSigWallet__OwnersRequired();
        if (
            _numConfirmationsRequired == 0 ||
            _numConfirmationsRequired > _owners.length
        ) {
            revert MultiSigWallet__InvalidThreshold();
        }

        for (uint256 i = 0; i < _owners.length; ) {
            address owner_ = _owners[i];
            if (owner_ == address(0)) revert MultiSigWallet__ZeroAddress();
            if (isOwner[owner_]) revert MultiSigWallet__DuplicateOwner();

            isOwner[owner_] = true;
            owners.push(owner_);

            unchecked {
                ++i;
            }
        }

        numConfirmationsRequired = _numConfirmationsRequired;
    }

    // ============ Receive / Fallback ============
    receive() external payable {
        emit Deposit(msg.sender, msg.value, address(this).balance);
    }

    // ============ Core Functions ============

    /**
     * @notice Submit a new transaction for confirmation.
     * @param _to Destination address.
     * @param _value ETH value to send.
     * @param _data Calldata for contract interaction (empty for pure ETH transfer).
     * @return txIndex The index of the newly created transaction.
     */
    function submitTransaction(
        address _to,
        uint256 _value,
        bytes calldata _data
    ) external onlyOwner returns (uint256 txIndex) {
        if (_to == address(0)) revert MultiSigWallet__ZeroAddress();

        txIndex = transactions.length;

        transactions.push(
            Transaction({
                to: _to,
                value: _value,
                data: _data,
                executed: false,
                numConfirmations: 0
            })
        );

        emit SubmitTransaction(msg.sender, txIndex, _to, _value, _data);
    }

    /**
     * @notice Confirm a pending transaction.
     * @param _txIndex Index of the transaction.
     */
    function confirmTransaction(uint256 _txIndex)
        external
        onlyOwner
        txExists(_txIndex)
        notExecuted(_txIndex)
        notConfirmed(_txIndex)
    {
        Transaction storage transaction = transactions[_txIndex];
        transaction.numConfirmations += 1;
        isConfirmed[_txIndex][msg.sender] = true;

        emit ConfirmTransaction(msg.sender, _txIndex);
    }

    /**
     * @notice Revoke a previous confirmation.
     * @param _txIndex Index of the transaction.
     */
    function revokeConfirmation(uint256 _txIndex)
        external
        onlyOwner
        txExists(_txIndex)
        notExecuted(_txIndex)
    {
        if (!isConfirmed[_txIndex][msg.sender]) revert MultiSigWallet__NotConfirmed();

        Transaction storage transaction = transactions[_txIndex];
        transaction.numConfirmations -= 1;
        isConfirmed[_txIndex][msg.sender] = false;

        emit RevokeConfirmation(msg.sender, _txIndex);
    }

    /**
     * @notice Execute a transaction once the required number of confirmations is reached.
     * @param _txIndex Index of the transaction.
     * @dev Protected against reentrancy. Reverts if the external call fails.
     */
    function executeTransaction(uint256 _txIndex)
        external
        nonReentrant
        onlyOwner
        txExists(_txIndex)
        notExecuted(_txIndex)
    {
        Transaction storage transaction = transactions[_txIndex];

        if (transaction.numConfirmations < numConfirmationsRequired) {
            revert MultiSigWallet__CannotExecute();
        }

        transaction.executed = true;

        (bool success, ) = transaction.to.call{value: transaction.value}(
            transaction.data
        );
        if (!success) revert MultiSigWallet__TxFailed();

        emit ExecuteTransaction(msg.sender, _txIndex);
    }

    // ============ View Functions ============

    function getOwners() external view returns (address[] memory) {
        return owners;
    }

    function getTransactionCount() external view returns (uint256) {
        return transactions.length;
    }

    function getTransaction(uint256 _txIndex)
        external
        view
        returns (
            address to,
            uint256 value,
            bytes memory data,
            bool executed,
            uint256 numConfirmations
        )
    {
        if (_txIndex >= transactions.length) revert MultiSigWallet__TxDoesNotExist();
        Transaction storage transaction = transactions[_txIndex];
        return (
            transaction.to,
            transaction.value,
            transaction.data,
            transaction.executed,
            transaction.numConfirmations
        );
    }

    function isTransactionConfirmed(uint256 _txIndex, address _owner)
        external
        view
        returns (bool)
    {
        return isConfirmed[_txIndex][_owner];
    }
}
