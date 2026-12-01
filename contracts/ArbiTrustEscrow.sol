// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

interface IERC20Minimal {
    function balanceOf(address account) external view returns (uint256);
    function transfer(address recipient, uint256 amount) external returns (bool);
    function transferFrom(address sender, address recipient, uint256 amount) external returns (bool);
}

/// @notice Pre-build baseline: single-milestone ERC20 escrow. Not audited.
/// @dev Use only reviewed, non-rebasing, non-fee-on-transfer tokens.
contract ArbiTrustEscrow {
    enum State { Funded, Submitted, Disputed, Released, Refunded, Resolved }
    struct Agreement {
        address buyer;
        address seller;
        address arbiter;
        uint256 amount;
        uint64 deadline;
        uint64 submittedAt;
        State state;
        bytes32 evidenceHash;
    }
    IERC20Minimal public immutable token;
    uint64 public constant REVIEW_PERIOD = 3 days;
    uint256 public nextId = 1;
    uint256 public outstanding;
    mapping(uint256 => Agreement) public agreements;
    uint256 private lock = 1;
    event Created(uint256 indexed id, address indexed buyer, address indexed seller, uint256 amount, address arbiter, uint64 deadline);
    event Submitted(uint256 indexed id, bytes32 evidenceHash);
    event Disputed(uint256 indexed id, address indexed initiator);
    event Settled(uint256 indexed id, State state, uint256 sellerAmount, uint256 buyerAmount);
    error Invalid();
    error Unauthorized();
    error TransferFailed();
    modifier nonReentrant() { if (lock != 1) revert Invalid(); lock = 2; _; lock = 1; }
    constructor(address tokenAddress) { if (tokenAddress.code.length == 0) revert Invalid(); token = IERC20Minimal(tokenAddress); }
    function create(address seller, address arbiter, uint256 amount, uint64 deadline) external nonReentrant returns (uint256 id) {
        if (seller == address(0) || arbiter == address(0) || seller == msg.sender || arbiter == msg.sender || seller == arbiter || amount == 0 || deadline <= block.timestamp) revert Invalid();
        uint256 beforeBalance = token.balanceOf(address(this));
        _call(abi.encodeCall(IERC20Minimal.transferFrom, (msg.sender, address(this), amount)));
        if (token.balanceOf(address(this)) - beforeBalance != amount) revert TransferFailed();
        id = nextId++;
        agreements[id] = Agreement(msg.sender, seller, arbiter, amount, deadline, 0, State.Funded, bytes32(0));
        outstanding += amount;
        emit Created(id, msg.sender, seller, amount, arbiter, deadline);
    }
    function submit(uint256 id, bytes32 evidenceHash) external nonReentrant {
        Agreement storage a = _get(id);
        if (msg.sender != a.seller) revert Unauthorized();
        if (a.state != State.Funded || block.timestamp >= a.deadline || evidenceHash == bytes32(0)) revert Invalid();
        a.state = State.Submitted; a.submittedAt = uint64(block.timestamp); a.evidenceHash = evidenceHash;
        emit Submitted(id, evidenceHash);
    }
    function release(uint256 id) external nonReentrant {
        Agreement storage a = _get(id);
        if (msg.sender != a.buyer) revert Unauthorized();
        if (a.state != State.Submitted) revert Invalid();
        _settle(id, a, State.Released, a.amount);
    }
    function claim(uint256 id) external nonReentrant {
        Agreement storage a = _get(id);
        if (msg.sender != a.seller) revert Unauthorized();
        if (a.state != State.Submitted || block.timestamp < uint256(a.submittedAt) + REVIEW_PERIOD) revert Invalid();
        _settle(id, a, State.Released, a.amount);
    }
    function refund(uint256 id) external nonReentrant {
        Agreement storage a = _get(id);
        if (msg.sender != a.buyer) revert Unauthorized();
        if (a.state != State.Funded || block.timestamp < a.deadline) revert Invalid();
        _settle(id, a, State.Refunded, 0);
    }
    function dispute(uint256 id) external nonReentrant {
        Agreement storage a = _get(id);
        if (msg.sender != a.buyer && msg.sender != a.seller) revert Unauthorized();
        if (a.state == State.Funded) { if (block.timestamp >= a.deadline) revert Invalid(); }
        else if (a.state == State.Submitted) { if (block.timestamp >= uint256(a.submittedAt) + REVIEW_PERIOD) revert Invalid(); }
        else revert Invalid();
        a.state = State.Disputed; emit Disputed(id, msg.sender);
    }
    function resolve(uint256 id, uint16 sellerBps) external nonReentrant {
        Agreement storage a = _get(id);
        if (msg.sender != a.arbiter) revert Unauthorized();
        if (a.state != State.Disputed || sellerBps > 10_000) revert Invalid();
        uint256 sellerAmount = (a.amount / 10_000) * sellerBps + ((a.amount % 10_000) * sellerBps) / 10_000;
        _settle(id, a, State.Resolved, sellerAmount);
    }
    function _get(uint256 id) private view returns (Agreement storage a) { a = agreements[id]; if (a.buyer == address(0)) revert Invalid(); }
    function _settle(uint256 id, Agreement storage a, State terminal, uint256 sellerAmount) private {
        uint256 buyerAmount = a.amount - sellerAmount;
        a.state = terminal; outstanding -= a.amount;
        if (sellerAmount != 0) _call(abi.encodeCall(IERC20Minimal.transfer, (a.seller, sellerAmount)));
        if (buyerAmount != 0) _call(abi.encodeCall(IERC20Minimal.transfer, (a.buyer, buyerAmount)));
        emit Settled(id, terminal, sellerAmount, buyerAmount);
    }
    function _call(bytes memory data) private {
        (bool success, bytes memory result) = address(token).call(data);
        if (!success || (result.length != 0 && (result.length != 32 || !abi.decode(result, (bool))))) revert TransferFailed();
    }
}
