// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

import "@openzeppelin/contracts-upgradeable/token/ERC20/ERC20Upgradeable.sol";
import "@openzeppelin/contracts-upgradeable/token/ERC20/extensions/ERC20BurnableUpgradeable.sol";
import "@openzeppelin/contracts-upgradeable/security/PausableUpgradeable.sol";
import "@openzeppelin/contracts-upgradeable/access/AccessControlUpgradeable.sol";
import "@openzeppelin/contracts-upgradeable/proxy/utils/Initializable.sol";
import "@openzeppelin/contracts-upgradeable/proxy/utils/UUPSUpgradeable.sol";
import "./BWKToken.sol";

contract BWKTokenV2 is BWKToken {
    // New state variables for V2
    uint256 public antiWhaleThreshold;
    bool public antiWhaleEnabled;
    mapping(address => bool) public isExcludedFromAntiWhale;

    // New events for V2
    event AntiWhaleThresholdUpdated(uint256 threshold);
    event AntiWhaleEnabledUpdated(bool enabled);
    event AddressExcludedFromAntiWhale(address indexed account, bool excluded);

    /// @custom:oz-upgrades-unsafe-allow constructor
    constructor() {
        _disableInitializers();
    }

    // This function will be used when upgrading from V1 to V2
    function initializeV2() public reinitializer(2) {
        // Set default values for new V2 variables
        antiWhaleThreshold = TOTAL_SUPPLY * 5 / 1000; // 0.5% of total supply
        antiWhaleEnabled = true;

        // Exclude important addresses from anti-whale check
        isExcludedFromAntiWhale[treasuryAddress] = true;
        isExcludedFromAntiWhale[rewardDistributor] = true;
        isExcludedFromAntiWhale[address(this)] = true;
    }

    // Override _update to integrate anti-whale functionality along with fee processing and limits
    function _update(
        address from,
        address to,
        uint256 amount
    ) internal override {
        // Apply anti-whale check if enabled
        if (antiWhaleEnabled && 
            !isExcludedFromAntiWhale[from] && 
            !isExcludedFromAntiWhale[to] && 
            from != address(0) && // Exclude minting
            to != address(0) &&   // Exclude burning
            amount > antiWhaleThreshold
        ) {
            revert("BWKTokenV2: transfer amount exceeds anti-whale threshold");
        }

        // Call the parent _update which handles fee deductions, cooldowns, and limits
        super._update(from, to, amount);
    }

    // Governance functions for anti-whale feature
    function setAntiWhaleThreshold(uint256 threshold) external onlyGovernance {
        require(threshold > 0, "BWKTokenV2: threshold must be greater than 0");
        antiWhaleThreshold = threshold;
        emit AntiWhaleThresholdUpdated(threshold);
    }

    function setAntiWhaleEnabled(bool enabled) external onlyGovernance {
        antiWhaleEnabled = enabled;
        emit AntiWhaleEnabledUpdated(enabled);
    }

    function excludeFromAntiWhale(address account, bool excluded) external onlyGovernance {
        isExcludedFromAntiWhale[account] = excluded;
        emit AddressExcludedFromAntiWhale(account, excluded);
    }

    // Enhanced dashboard data view function including anti-whale parameters
    function getDashboardDataV2() external view returns (
        uint256 circulatingSupply,
        uint256 burnedTokens,
        uint256 totalBurn,
        uint256 totalRewards,
        uint256 totalTreasury,
        uint256 transactions,
        uint256 launchTime,
        uint256 projectAge,
        bool isAntiWhaleActive,
        uint256 currentAntiWhaleThreshold
    ) {
        // Instead of making an external call to this.getDashboardData(), we access the stored values directly
        circulatingSupply = totalSupply();
        burnedTokens = TOTAL_SUPPLY - circulatingSupply;
        totalBurn = totalBurnedByFees;
        totalRewards = totalRewardsDistributed;
        totalTreasury = totalTreasuryFees;
        transactions = totalTransactions;
        launchTime = launchTimestamp;
        projectAge = block.timestamp - launchTimestamp;

        // Add V2 specific anti-whale data
        isAntiWhaleActive = antiWhaleEnabled;
        currentAntiWhaleThreshold = antiWhaleThreshold;
    }

    // Version identifier for BWKTokenV2
    function getVersion() external pure returns (string memory) {
        return "v2.0.0";
    }
}
