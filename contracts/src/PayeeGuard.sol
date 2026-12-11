// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

/// @notice Minimal ERC-20 surface PayeeGuard needs (tUSD8 on Aevum testnet).
interface IERC20Permit {
    function transferFrom(address from, address to, uint256 amount) external returns (bool);
    function permit(
        address owner,
        address spender,
        uint256 value,
        uint256 deadline,
        uint8 v,
        bytes32 r,
        bytes32 s
    ) external;
}

/// @title PayeeGuard — Confirmation-of-Payee invoices for tUSD8 on Aevum
/// @notice A merchant binds a human-readable payee name to their address and
///         issues exact-amount invoices against that name. Before paying, the
///         payer sees the name the invoice was issued under and the contract
///         re-checks, at payment time, that the name still resolves to the
///         invoice's merchant. Payment is exact-amount only, single-use and
///         expiry-bound, and funds move payer -> merchant directly: this
///         contract never custodies tokens.
/// @dev    Safety choices, deliberately stricter than a plain checkout:
///         - exact amount enforced by the invoice, not chosen by the payer
///           (no underpayment / front-run "mark as paid" trick);
///         - invoice ids mix in a merchant-chosen salt + nonce, so they are
///           unguessable and cannot be enumerated or griefed;
///         - payee-name transfers are two-step (propose + accept by the new
///           address), so a name can never be silently re-pointed;
///         - if a name moves after an invoice was issued, paying that invoice
///           reverts instead of paying whoever holds the name now;
///         - checks-effects-interactions + a reentrancy lock on payment.
contract PayeeGuard {
    IERC20Permit public immutable token;

    enum Status {
        None,
        Open,
        Paid,
        Cancelled
    }

    struct Invoice {
        address merchant;
        bytes32 nameHash;
        uint256 amount;
        uint64 expiry;
        bytes32 memoHash;
        Status status;
        address payer;
    }

    /// @notice nameHash -> address the name currently pays.
    mapping(bytes32 => address) public payeeOf;
    /// @notice nameHash -> pending new address (two-step transfer).
    mapping(bytes32 => address) public pendingPayeeOf;
    mapping(bytes32 => Invoice) private _invoices;

    uint256 private _nonce;
    uint256 private _lock = 1;

    uint256 public constant MAX_INVOICE_TTL = 90 days;

    event PayeeRegistered(bytes32 indexed nameHash, string name, address indexed account);
    event PayeeTransferProposed(bytes32 indexed nameHash, address indexed from, address indexed to);
    event PayeeTransferAccepted(bytes32 indexed nameHash, address indexed from, address indexed to);
    event PayeeTransferCancelled(bytes32 indexed nameHash, address indexed from);
    event InvoiceCreated(
        bytes32 indexed invoiceId,
        address indexed merchant,
        bytes32 indexed nameHash,
        uint256 amount,
        uint64 expiry,
        bytes32 memoHash
    );
    event InvoicePaid(bytes32 indexed invoiceId, address indexed payer, address indexed merchant, uint256 amount);
    event InvoiceCancelled(bytes32 indexed invoiceId, address indexed merchant);

    error InvalidName();
    error NameTaken();
    error AlreadyYours();
    error NotPayeeOwner();
    error ZeroAddress();
    error NoPendingTransfer();
    error InvalidAmount();
    error InvalidExpiry();
    error InvoiceNotFound();
    error InvoiceNotOpen();
    error InvoiceExpired();
    error NameMismatch();
    error PayeeChanged();
    error TransferFailed();
    error Reentrant();

    modifier nonReentrant() {
        if (_lock != 1) revert Reentrant();
        _lock = 2;
        _;
        _lock = 1;
    }

    constructor(address token_) {
        if (token_ == address(0)) revert ZeroAddress();
        token = IERC20Permit(token_);
    }

    // ------------------------------------------------------------------ names

    function hashName(string calldata name) public pure returns (bytes32) {
        return keccak256(bytes(name));
    }

    function _validateName(string calldata name) internal pure returns (bytes32) {
        uint256 len = bytes(name).length;
        if (len < 3 || len > 32) revert InvalidName();
        return keccak256(bytes(name));
    }

    /// @notice Claim a human payee name for msg.sender. First come, unique.
    function registerPayee(string calldata name) external returns (bytes32 nameHash) {
        nameHash = _validateName(name);
        address current = payeeOf[nameHash];
        if (current == msg.sender) revert AlreadyYours();
        if (current != address(0)) revert NameTaken();
        payeeOf[nameHash] = msg.sender;
        emit PayeeRegistered(nameHash, name, msg.sender);
    }

    /// @notice Step 1 of moving a name: current owner proposes the new address.
    function proposePayeeTransfer(string calldata name, address newAccount) external {
        bytes32 nameHash = _validateName(name);
        if (payeeOf[nameHash] != msg.sender) revert NotPayeeOwner();
        if (newAccount == address(0)) revert ZeroAddress();
        if (newAccount == msg.sender) revert AlreadyYours();
        pendingPayeeOf[nameHash] = newAccount;
        emit PayeeTransferProposed(nameHash, msg.sender, newAccount);
    }

    /// @notice Step 2: the proposed address accepts, proving it controls the key.
    function acceptPayeeTransfer(string calldata name) external {
        bytes32 nameHash = _validateName(name);
        if (pendingPayeeOf[nameHash] != msg.sender) revert NoPendingTransfer();
        address from = payeeOf[nameHash];
        payeeOf[nameHash] = msg.sender;
        delete pendingPayeeOf[nameHash];
        emit PayeeTransferAccepted(nameHash, from, msg.sender);
    }

    function cancelPayeeTransfer(string calldata name) external {
        bytes32 nameHash = _validateName(name);
        if (payeeOf[nameHash] != msg.sender) revert NotPayeeOwner();
        delete pendingPayeeOf[nameHash];
        emit PayeeTransferCancelled(nameHash, msg.sender);
    }

    /// @notice Confirmation-of-payee check a wallet/UI runs before signing.
    /// @return matches True iff `name` currently pays `expected`.
    /// @return actual  The address `name` actually pays (zero if unregistered).
    function verifyPayee(string calldata name, address expected) external view returns (bool matches, address actual) {
        actual = payeeOf[keccak256(bytes(name))];
        matches = actual != address(0) && actual == expected;
    }

    // --------------------------------------------------------------- invoices

    /// @notice Issue an exact-amount invoice under a name you own.
    /// @param salt Merchant-chosen secret/random value; makes the id unguessable.
    function createInvoice(
        string calldata name,
        uint256 amount,
        uint64 expiry,
        bytes32 memoHash,
        bytes32 salt
    ) external returns (bytes32 invoiceId) {
        bytes32 nameHash = _validateName(name);
        if (payeeOf[nameHash] != msg.sender) revert NotPayeeOwner();
        if (amount == 0) revert InvalidAmount();
        if (expiry <= block.timestamp || expiry > block.timestamp + MAX_INVOICE_TTL) revert InvalidExpiry();

        invoiceId = keccak256(
            abi.encode(block.chainid, address(this), msg.sender, nameHash, amount, expiry, memoHash, salt, _nonce++)
        );
        _invoices[invoiceId] = Invoice({
            merchant: msg.sender,
            nameHash: nameHash,
            amount: amount,
            expiry: expiry,
            memoHash: memoHash,
            status: Status.Open,
            payer: address(0)
        });
        emit InvoiceCreated(invoiceId, msg.sender, nameHash, amount, expiry, memoHash);
    }

    function getInvoice(bytes32 invoiceId) external view returns (Invoice memory) {
        Invoice memory inv = _invoices[invoiceId];
        if (inv.status == Status.None) revert InvoiceNotFound();
        return inv;
    }

    /// @notice Pay an invoice after confirming the payee name. Exact amount is
    ///         taken from the invoice; the payer cannot underpay or overpay.
    /// @param expectedName The payee name shown to the payer (e.g. in the
    ///        payment link). Reverts if it is not the invoice's name, or if
    ///        the name no longer resolves to the invoice merchant.
    function payInvoice(bytes32 invoiceId, string calldata expectedName) external nonReentrant {
        _pay(invoiceId, expectedName);
    }

    /// @notice One-transaction payment using an EIP-2612 permit (tUSD8 supports it).
    function payInvoiceWithPermit(
        bytes32 invoiceId,
        string calldata expectedName,
        uint256 deadline,
        uint8 v,
        bytes32 r,
        bytes32 s
    ) external nonReentrant {
        Invoice memory inv = _invoices[invoiceId];
        if (inv.status == Status.None) revert InvoiceNotFound();
        // Permit first so a bad signature fails before any state change.
        token.permit(msg.sender, address(this), inv.amount, deadline, v, r, s);
        _pay(invoiceId, expectedName);
    }

    function _pay(bytes32 invoiceId, string calldata expectedName) internal {
        Invoice storage inv = _invoices[invoiceId];
        if (inv.status == Status.None) revert InvoiceNotFound();
        if (inv.status != Status.Open) revert InvoiceNotOpen();
        if (block.timestamp > inv.expiry) revert InvoiceExpired();
        if (keccak256(bytes(expectedName)) != inv.nameHash) revert NameMismatch();
        if (payeeOf[inv.nameHash] != inv.merchant) revert PayeeChanged();

        // Effects before interaction; a failed transfer reverts everything.
        inv.status = Status.Paid;
        inv.payer = msg.sender;

        _safeTransferFrom(msg.sender, inv.merchant, inv.amount);
        emit InvoicePaid(invoiceId, msg.sender, inv.merchant, inv.amount);
    }

    /// @notice Merchant cancels an unpaid invoice (e.g. issued in error).
    function cancelInvoice(bytes32 invoiceId) external {
        Invoice storage inv = _invoices[invoiceId];
        if (inv.status == Status.None) revert InvoiceNotFound();
        if (inv.merchant != msg.sender) revert NotPayeeOwner();
        if (inv.status != Status.Open) revert InvoiceNotOpen();
        inv.status = Status.Cancelled;
        emit InvoiceCancelled(invoiceId, msg.sender);
    }

    /// @dev SafeERC20-style: tolerate tokens that return no bool, reject false.
    function _safeTransferFrom(address from, address to, uint256 amount) internal {
        (bool ok, bytes memory data) =
            address(token).call(abi.encodeWithSelector(IERC20Permit.transferFrom.selector, from, to, amount));
        if (!ok || (data.length != 0 && !abi.decode(data, (bool)))) revert TransferFailed();
    }
}
