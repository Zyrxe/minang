// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

import "@openzeppelin/contracts-upgradeable/token/ERC20/ERC20Upgradeable.sol";
import "@openzeppelin/contracts-upgradeable/token/ERC20/extensions/ERC20BurnableUpgradeable.sol";
import "@openzeppelin/contracts-upgradeable/security/PausableUpgradeable.sol";
import "@openzeppelin/contracts-upgradeable/access/AccessControlUpgradeable.sol";
import "@openzeppelin/contracts-upgradeable/proxy/utils/Initializable.sol";
import "@openzeppelin/contracts-upgradeable/proxy/utils/UUPSUpgradeable.sol";

contract BWKToken is Initializable, ERC20Upgradeable, ERC20BurnableUpgradeable, PausableUpgradeable, AccessControlUpgradeable, UUPSUpgradeable {
    bytes32 public constant GOVERNANCE_ROLE = keccak256("GOVERNANCE_ROLE");
    bytes32 public constant UPGRADER_ROLE = keccak256("UPGRADER_ROLE");

    uint256 public constant TOTAL_SUPPLY = 1_000_000_000_000 * 10**18; // 1 Trillion

    // Fee settings
    uint256 public burnFeeRate;
    uint256 public rewardFeeRate;
    uint256 public treasuryFeeRate;
    uint256 public totalFeeRate;

    // Addresses
    address public treasuryAddress;
    address public rewardDistributor;

    // Anti-bot settings
    bool public launchMode;
    uint256 public transferCooldown;
    mapping(address => uint256) public lastTransferTimestamp;
    mapping(address => bool) public isWhitelisted;
    mapping(address => bool) public isBlacklisted;
    mapping(address => bool) public isExcludedFromFee;

    // Max transaction and wallet limits
    uint256 public maxTransactionAmount;
    uint256 public maxWalletAmount;
    bool public limitsEnabled;
    mapping(address => bool) public isExcludedFromLimits;

    // Dashboard data
    uint256 public totalBurnedByFees;
    uint256 public totalRewardsDistributed;
    uint256 public totalTreasuryFees;
    uint256 public totalTransactions;
    uint256 public launchTimestamp;

    // Trading control
    bool public tradingEnabled;

    // Events
    event FeeCollected(uint256 burnAmount, uint256 rewardAmount, uint256 treasuryAmount);
    event FeeRatesUpdated(uint256 burnFeeRate, uint256 rewardFeeRate, uint256 treasuryFeeRate);
    event TreasuryAddressUpdated(address indexed oldAddress, address indexed newAddress);
    event RewardDistributorUpdated(address indexed oldAddress, address indexed newAddress);
    event AddressExcludedFromFee(address indexed account, bool excluded);
    event AddressWhitelisted(address indexed account, bool whitelisted);
    event AddressBlacklisted(address indexed account, bool blacklisted);
    event LaunchModeUpdated(bool enabled);
    event TransferCooldownUpdated(uint256 cooldown);
    event MaxTransactionAmountUpdated(uint256 amount);
    event MaxWalletAmountUpdated(uint256 amount);
    event LimitsEnabledUpdated(bool enabled);
    event AddressExcludedFromLimits(address indexed account, bool excluded);
    event TradingStatusUpdated(bool enabled);
    // New event for complete logging of transfers with fees applied
    event TransferWithFee(
        address indexed from,
        address indexed to,
        uint256 totalAmount,
        uint256 netAmount,
        uint256 burnAmount,
        uint256 rewardAmount,
        uint256 treasuryAmount
    );

    /// @custom:oz-upgrades-unsafe-allow constructor
    constructor() {
        _disableInitializers();
    }

    function initialize(address _treasuryAddress, address _rewardDistributor) public initializer {
        __ERC20_init("BWK Token", "BWK");
        __ERC20Burnable_init();
        __Pausable_init();
        __AccessControl_init();
        __UUPSUpgradeable_init();

        _grantRole(DEFAULT_ADMIN_ROLE, msg.sender);
        _grantRole(GOVERNANCE_ROLE, msg.sender);
        _grantRole(UPGRADER_ROLE, msg.sender);

        treasuryAddress = _treasuryAddress;
        rewardDistributor = _rewardDistributor;

        // Set fee rates
        burnFeeRate = 200; // 2%
        rewardFeeRate = 200; // 2%
        treasuryFeeRate = 100; // 1%
        totalFeeRate = burnFeeRate + rewardFeeRate + treasuryFeeRate;

        // Anti-bot settings
        launchMode = true;
        transferCooldown = 60; // 60 seconds cooldown

        // Set transaction and wallet limits
        maxTransactionAmount = TOTAL_SUPPLY * 1 / 100; // 1% of total supply
        maxWalletAmount = TOTAL_SUPPLY * 2 / 100; // 2% of total supply
        limitsEnabled = true;

        // Initialize dashboard data
        totalBurnedByFees = 0;
        totalRewardsDistributed = 0;
        totalTreasuryFees = 0;
        totalTransactions = 0;
        launchTimestamp = block.timestamp;

        // Trading is disabled at launch
        tradingEnabled = false;

        // Exclude important addresses from fees
        isExcludedFromFee[msg.sender] = true;
        isExcludedFromFee[address(this)] = true;
        isExcludedFromFee[_treasuryAddress] = true;
        isExcludedFromFee[_rewardDistributor] = true;

        // Exclude important addresses from limits
        isExcludedFromLimits[msg.sender] = true;
        isExcludedFromLimits[address(this)] = true;
        isExcludedFromLimits[_treasuryAddress] = true;
        isExcludedFromLimits[_rewardDistributor] = true;

        // Initial token distribution
        // Team 15%
        address teamAddress = msg.sender;
        _mint(teamAddress, TOTAL_SUPPLY * 15 / 100);

        // Staking 30%
        address stakingAddress = _rewardDistributor;
        _mint(stakingAddress, TOTAL_SUPPLY * 30 / 100);

        // Treasury 10%
        _mint(_treasuryAddress, TOTAL_SUPPLY * 10 / 100);

        // Liquidity 1%
        address liquidityAddress = msg.sender; // To be transferred to liquidity pool later
        _mint(liquidityAddress, TOTAL_SUPPLY * 1 / 100);

        // Marketing 10%
        address marketingAddress = msg.sender; // To be updated
        _mint(marketingAddress, TOTAL_SUPPLY * 10 / 100);

        // Airdrop 10%
        address airdropAddress = msg.sender; // To be updated
        _mint(airdropAddress, TOTAL_SUPPLY * 10 / 100);

        // DevFund 10%
        address devFundAddress = msg.sender; // To be updated
        _mint(devFundAddress, TOTAL_SUPPLY * 10 / 100);

        // Burn 5%
        _mint(address(this), TOTAL_SUPPLY * 5 / 100);
        _burn(address(this), TOTAL_SUPPLY * 5 / 100);

        // Reserve 9%
        address reserveAddress = msg.sender; // To be updated
        _mint(reserveAddress, TOTAL_SUPPLY * 9 / 100);
    }

    // Modifiers
    modifier onlyGovernance() {
        require(hasRole(GOVERNANCE_ROLE, msg.sender), "BWKToken: caller is not governance");
        _;
    }

    // Override _update (replaces _beforeTokenTransfer and _afterTokenTransfer in OZ v5)
    function _update(
        address from,
        address to,
        uint256 amount
    ) internal virtual override(ERC20Upgradeable) {
        // Check if paused
        if (paused()) {
            revert("BWKToken: token transfer while paused");
        }

        // Check blacklist
        if (isBlacklisted[from] || isBlacklisted[to]) {
            revert("BWKToken: address is blacklisted");
        }

        // Check if trading is enabled for non-excluded addresses
        if (!tradingEnabled && 
            from != address(0) && // Allow minting
            to != address(0) && // Allow burning
            !isWhitelisted[from] && 
            !isWhitelisted[to]) {
            revert("BWKToken: trading not enabled");
        }

        // Apply cooldown in launch mode unless whitelisted
        if (launchMode && !isWhitelisted[from] && !isWhitelisted[to] && from != address(0)) {
            if (lastTransferTimestamp[from] + transferCooldown > block.timestamp) {
                revert("BWKToken: transfer cooldown active");
            }
            lastTransferTimestamp[from] = block.timestamp;
        }

        // Check transaction and wallet limits
        if (limitsEnabled && 
            from != address(0) && // exclude minting
            to != address(0) && // exclude burning
            !isExcludedFromLimits[from] && 
            !isExcludedFromLimits[to]) {
            
            // Check max transaction amount
            if (amount > maxTransactionAmount) {
                revert("BWKToken: exceeds max transaction amount");
            }
            
            // Check max wallet amount for recipient
            if (to != address(0) && // Skip for burns
                balanceOf(to) + amount > maxWalletAmount) {
                revert("BWKToken: exceeds max wallet amount");
            }
        }

        // Update total transactions counter (only for actual transfers, not minting or burning)
        if (from != address(0) && to != address(0)) {
            totalTransactions += 1;
        }

        // Check if fee should be applied
        if (
            totalFeeRate > 0 &&
            !isExcludedFromFee[from] &&
            !isExcludedFromFee[to] &&
            from != address(0) && // exclude minting
            to != address(0) && // exclude burning
            from != address(this) &&
            to != address(this)
        ) {
            uint256 burnAmount = (amount * burnFeeRate) / 10000;
            uint256 rewardAmount = (amount * rewardFeeRate) / 10000;
            uint256 treasuryAmount = (amount * treasuryFeeRate) / 10000;
            uint256 totalFeeAmount = burnAmount + rewardAmount + treasuryAmount;

            // Transfer fees
            if (totalFeeAmount > 0) {
                // Burn fee
                if (burnAmount > 0) {
                    super._update(from, address(0xdead), burnAmount);
                    totalBurnedByFees += burnAmount;
                }

                // Reward fee
                if (rewardAmount > 0 && rewardDistributor != address(0)) {
                    super._update(from, rewardDistributor, rewardAmount);
                    totalRewardsDistributed += rewardAmount;
                }

                // Treasury fee
                if (treasuryAmount > 0 && treasuryAddress != address(0)) {
                    super._update(from, treasuryAddress, treasuryAmount);
                    totalTreasuryFees += treasuryAmount;
                }

                uint256 netAmount = amount - totalFeeAmount;
                // Transfer remaining amount
                super._update(from, to, netAmount);

                emit FeeCollected(burnAmount, rewardAmount, treasuryAmount);
                emit TransferWithFee(from, to, amount, netAmount, burnAmount, rewardAmount, treasuryAmount);
                return;
            }
        }

        super._update(from, to, amount);
    }

    // Governance functions
    function pause() public onlyGovernance {
        _pause();
    }

    function unpause() public onlyGovernance {
        _unpause();
    }

    function setFeeRates(
        uint256 _burnFeeRate,
        uint256 _rewardFeeRate,
        uint256 _treasuryFeeRate
    ) external onlyGovernance {
        require(_burnFeeRate + _rewardFeeRate + _treasuryFeeRate <= 1000, "BWKToken: fee too high"); // Max 10% total fee

        burnFeeRate = _burnFeeRate;
        rewardFeeRate = _rewardFeeRate;
        treasuryFeeRate = _treasuryFeeRate;
        totalFeeRate = _burnFeeRate + _rewardFeeRate + _treasuryFeeRate;

        emit FeeRatesUpdated(_burnFeeRate, _rewardFeeRate, _treasuryFeeRate);
    }

    function updateTreasuryAddress(address _treasuryAddress) external onlyGovernance {
        require(_treasuryAddress != address(0), "BWKToken: zero address");
        address oldTreasury = treasuryAddress;
        treasuryAddress = _treasuryAddress;
        isExcludedFromFee[_treasuryAddress] = true;
        isExcludedFromLimits[_treasuryAddress] = true;
        emit TreasuryAddressUpdated(oldTreasury, _treasuryAddress);
    }

    function updateRewardDistributor(address _rewardDistributor) external onlyGovernance {
        require(_rewardDistributor != address(0), "BWKToken: zero address");
        address oldDistributor = rewardDistributor;
        rewardDistributor = _rewardDistributor;
        isExcludedFromFee[_rewardDistributor] = true;
        isExcludedFromLimits[_rewardDistributor] = true;
        emit RewardDistributorUpdated(oldDistributor, _rewardDistributor);
    }

    function excludeFromFee(address account, bool excluded) external onlyGovernance {
        isExcludedFromFee[account] = excluded;
        emit AddressExcludedFromFee(account, excluded);
    }

    function setWhitelisted(address account, bool whitelisted) external onlyGovernance {
        isWhitelisted[account] = whitelisted;
        emit AddressWhitelisted(account, whitelisted);
    }

    function setBlacklisted(address account, bool blacklisted) external onlyGovernance {
        isBlacklisted[account] = blacklisted;
        emit AddressBlacklisted(account, blacklisted);
    }

    function setLaunchMode(bool enabled) external onlyGovernance {
        launchMode = enabled;
        emit LaunchModeUpdated(enabled);
    }

    function setTransferCooldown(uint256 cooldown) external onlyGovernance {
        transferCooldown = cooldown;
        emit TransferCooldownUpdated(cooldown);
    }

    // Trading control function
    function enableTrading(bool enabled) external onlyGovernance {
        tradingEnabled = enabled;
        emit TradingStatusUpdated(enabled);
    }

    // Transaction and wallet limit functions
    function setMaxTransactionAmount(uint256 amount) external onlyGovernance {
        require(amount >= TOTAL_SUPPLY / 1000, "BWKToken: amount too low"); // Min 0.1% of total supply
        maxTransactionAmount = amount;
        emit MaxTransactionAmountUpdated(amount);
    }

    function setMaxWalletAmount(uint256 amount) external onlyGovernance {
        require(amount >= TOTAL_SUPPLY / 500, "BWKToken: amount too low"); // Min 0.2% of total supply
        maxWalletAmount = amount;
        emit MaxWalletAmountUpdated(amount);
    }

    function setLimitsEnabled(bool enabled) external onlyGovernance {
        limitsEnabled = enabled;
        emit LimitsEnabledUpdated(enabled);
    }

    function excludeFromLimits(address account, bool excluded) external onlyGovernance {
        isExcludedFromLimits[account] = excluded;
        emit AddressExcludedFromLimits(account, excluded);
    }

    // Dashboard data view functions
    function getDashboardData() external view returns (
        uint256 circulatingSupply,
        uint256 burnedTokens,
        uint256 totalBurn,
        uint256 totalRewards,
        uint256 totalTreasury,
        uint256 transactions,
        uint256 launchTime,
        uint256 projectAge
    ) {
        circulatingSupply = totalSupply();
        burnedTokens = TOTAL_SUPPLY - circulatingSupply;
        totalBurn = totalBurnedByFees;
        totalRewards = totalRewardsDistributed;
        totalTreasury = totalTreasuryFees;
        transactions = totalTransactions;
        launchTime = launchTimestamp;
        projectAge = block.timestamp - launchTimestamp;
    }

    function getFeeData() external view returns (
        uint256 burn,
        uint256 reward,
        uint256 treasury,
        uint256 total
    ) {
        burn = burnFeeRate;
        reward = rewardFeeRate;
        treasury = treasuryFeeRate;
        total = totalFeeRate;
    }

    function _authorizeUpgrade(address newImplementation) internal override onlyRole(GOVERNANCE_ROLE) {}
}
