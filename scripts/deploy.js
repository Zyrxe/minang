// scripts/deploy.js
const { ethers, upgrades } = require("hardhat");

async function main() {
  console.log("Deploying BWK Token...");

  // Get the contract factory
  const BWKToken = await ethers.getContractFactory("BWKToken");

  // Define treasury and reward distributor addresses
  const [deployer] = await ethers.getSigners();
  
  // For testnet/mainnet, replace these with actual addresses
  const treasuryAddress = deployer.address; // Replace with actual treasury address
  const rewardDistributorAddress = deployer.address; // Replace with actual reward distributor address

  // Deploy as upgradeable contract
  const token = await upgrades.deployProxy(BWKToken, 
    [treasuryAddress, rewardDistributorAddress],
    { initializer: 'initialize', kind: 'uups' }
  );

  await token.deployed();

  console.log("BWK Token deployed to:", token.address);
  console.log("Implementation address:", await upgrades.erc1967.getImplementationAddress(token.address));
  console.log("Admin address:", await upgrades.erc1967.getAdminAddress(token.address));
  
  // Note: Trading is disabled by default. Governance needs to enable it when ready.
  console.log("\nReminder: Trading is disabled by default. The governance role holder needs to enable it when ready.");
  console.log("To enable trading, call the enableTrading(true) function.");
}

main()
  .then(() => process.exit(0))
  .catch((error) => {
    console.error(error);
    process.exit(1);
  });
