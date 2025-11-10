// SPDX-License-Identifier: MIT
pragma solidity 0.8.30;

import "https://github.com/OpenZeppelin/openzeppelin-contracts/blob/master/contracts/access/Ownable.sol";

// contract Owned{
//     address owner;

//     constructor(){
//         owner = msg.sender;
//     }

//     modifier onlyOwner(){
//         require(msg.sender == owner, "You are not the owner");
//         _;
//     }
// }

contract Creator{
    address creator;

    constructor(address _creator) {
        creator = _creator;
    }

    modifier onlyCreator(){
        require(msg.sender == creator, "You are not the creator");
        _;
    }
}

contract SharedWallet is Ownable, Creator {
    enum AllowanceType { Daily, Weekly, Monthly }
    bool private _isActive = true;
    uint public feePercent = 1; // 1% fee by default

    constructor(address _creator) Creator(_creator) Ownable(msg.sender) {}

    struct Allowance{
        uint maxWithdrawAmount; // Maximum allowed to withdraw in the period
        AllowanceType allowanceType; // Daily, Weekly, Monthly
        uint lastWithdrawn; //save the last time you withdrew
        uint withdrawnInPeriod; // Track amount withdrawn within current period
    }
    mapping (address => bool) allowedWithdrawers;
    mapping  (address => Allowance) allowance;

    modifier isActive(){ // modifier that checks if the contract is active
        require(_isActive, "Contract is not active");
        _;
    }

    function setIsActive(bool value) onlyOwner public{
        _isActive = value;
    }

    function setFeePercent(uint _fee) onlyOwner public{
        require(_fee <= 100, "Fee cannot exceed 100%");
        feePercent = _fee;
    }

    event AllowanceSet( address indexed _for, uint _maxAmount, AllowanceType _allowanceType);

    // Add or update a withdrawer
    function setAllowance(uint _maxWithdrawAmountInEther, AllowanceType _allowanceType, address _address)public onlyCreator isActive{
        //add them to allowedWithdrawers
        allowedWithdrawers[_address] = true;

        uint _amountWei = _maxWithdrawAmountInEther * 1 ether;
        allowance[_address] = Allowance({maxWithdrawAmount: _amountWei, allowanceType: AllowanceType(_allowanceType), lastWithdrawn: 0, withdrawnInPeriod: 0});
        emit AllowanceSet(_address, _maxWithdrawAmountInEther, AllowanceType(_allowanceType));
    }

    event Withdrawn(
        address indexed withdrawer,
        uint amount,
        uint timestamp,
        AllowanceType allowanceType
    );

    function getBalance() public view returns(uint){
        return address(this).balance;
    }

    function getBalanceInEther() view public returns(uint){
        return address(this).balance / 1 ether;
    }

    function getOwner() public view returns(address){
        return owner();
    }

    function getCreator() public view returns(address){
        return creator;
    }

    function withdrawAllMoney(address payable to) public onlyCreator isActive{
        require(this.getBalance() > 0, "Insufficient Funds");
        to.transfer(this.getBalance());
    }

    // Withdraw function respecting allowance
    function withdraw(uint _amountInEther) public isActive{
        uint _amountWei = _amountInEther * 1 ether;
        require(allowedWithdrawers[msg.sender],"You are not allowed to withdraw money!!");

        Allowance storage userAllowance = allowance[msg.sender];

        uint timeElapsed = block.timestamp - userAllowance.lastWithdrawn;
        uint allowanceDuration = getAllowanceTypeDuration(userAllowance.allowanceType);

        //reset allowance period if duration has ended
        if(timeElapsed >= allowanceDuration){
            userAllowance.withdrawnInPeriod = 0;
            userAllowance.lastWithdrawn = block.timestamp;
        }

        //check if user reached there max withdraw amount
        require(userAllowance.withdrawnInPeriod + _amountWei <= userAllowance.maxWithdrawAmount, "You have reached your max withdrawal amount");
        require(this.getBalance() > 0, "Insufficient balance");

        userAllowance.withdrawnInPeriod += _amountWei;

        // Calculate fee
        uint fee = (_amountWei * feePercent) / 100;
        uint amountAfterFee = _amountWei - fee;

        // Transfer fee to owner
        (bool feeSent, ) = payable(owner()).call{value: fee}("");
        require(feeSent, "Fee transfer failed");

        //send to the user        
        payable(msg.sender).transfer(_amountWei);
         // Emit event using the memory copy
        emit Withdrawn(msg.sender, amountAfterFee, block.timestamp, userAllowance.allowanceType);

    }

    function getAllowanceTypeDuration(AllowanceType _allowanceType) internal pure returns(uint){
        if(_allowanceType == AllowanceType.Daily) return 1 days;
        if(_allowanceType == AllowanceType.Weekly) return 7 days;
        if(_allowanceType == AllowanceType.Monthly) return 30 days;
        revert("Invalid allowance type");
    }

    receive() external payable { }
    fallback() external payable { }
}
