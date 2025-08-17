# File: Setup-SOAProfiles.ps1

Write-Host "🚀 Setting up SOA Platform AWS profiles..." -ForegroundColor Green

$STACK_NAME = "soa-multi-account-org"

# Kiểm tra stack tồn tại
Write-Host "📋 Checking CloudFormation stack..." -ForegroundColor Yellow
$stackExists = aws cloudformation describe-stacks --stack-name $STACK_NAME 2>$null
if ($LASTEXITCODE -ne 0) {
    Write-Host "❌ CloudFormation stack '$STACK_NAME' not found!" -ForegroundColor Red
    exit 1
}

# Lấy Account IDs
Write-Host "📋 Getting account IDs from CloudFormation..." -ForegroundColor Yellow

$DEV_ACCOUNT_ID = aws cloudformation describe-stacks `
    --stack-name $STACK_NAME `
    --query 'Stacks[0].Outputs[?OutputKey==`DevelopmentAccountId`].OutputValue' `
    --output text

$PROD_ACCOUNT_ID = aws cloudformation describe-stacks `
    --stack-name $STACK_NAME `
    --query 'Stacks[0].Outputs[?OutputKey==`ProductionAccountId`].OutputValue' `
    --output text

$MGMT_ACCOUNT_ID = aws sts get-caller-identity --query 'Account' --output text

Write-Host "Account IDs:" -ForegroundColor Cyan
Write-Host "  Management: $MGMT_ACCOUNT_ID" -ForegroundColor White
Write-Host "  Development: $DEV_ACCOUNT_ID" -ForegroundColor White
Write-Host "  Production: $PROD_ACCOUNT_ID" -ForegroundColor White

# Tạo organization profiles
Write-Host "🔧 Creating organization access profiles..." -ForegroundColor Yellow
aws configure set role_arn "arn:aws:iam::${DEV_ACCOUNT_ID}:role/OrganizationAccountAccessRole" --profile soa-dev
aws configure set source_profile default --profile soa-dev
aws configure set role_session_name "SOADevSession" --profile soa-dev
aws configure set region us-east-1 --profile soa-dev

aws configure set role_arn "arn:aws:iam::${PROD_ACCOUNT_ID}:role/OrganizationAccountAccessRole" --profile soa-prod
aws configure set source_profile default --profile soa-prod
aws configure set role_session_name "SOAProdSession" --profile soa-prod
aws configure set region us-east-1 --profile soa-prod

# Tạo cross-account profiles
Write-Host "🔐 Creating MFA-enabled cross-account profiles..." -ForegroundColor Yellow
$DEV_CROSS_ROLE = aws cloudformation describe-stacks `
    --stack-name $STACK_NAME `
    --query 'Stacks[0].Outputs[?OutputKey==`CrossAccountRoleDevArn`].OutputValue' `
    --output text

$PROD_CROSS_ROLE = aws cloudformation describe-stacks `
    --stack-name $STACK_NAME `
    --query 'Stacks[0].Outputs[?OutputKey==`CrossAccountRoleProdArn`].OutputValue' `
    --output text

aws configure set role_arn $DEV_CROSS_ROLE --profile soa-dev-mfa
aws configure set source_profile default --profile soa-dev-mfa
aws configure set role_session_name "SOADevMFASession" --profile soa-dev-mfa
aws configure set region us-east-1 --profile soa-dev-mfa

aws configure set role_arn $PROD_CROSS_ROLE --profile soa-prod-mfa
aws configure set source_profile default --profile soa-prod-mfa
aws configure set role_session_name "SOAProdMFASession" --profile soa-prod-mfa
aws configure set region us-east-1 --profile soa-prod-mfa

Write-Host ""
Write-Host "✅ All profiles created successfully!" -ForegroundColor Green
Write-Host ""
Write-Host "Usage examples:" -ForegroundColor Cyan
Write-Host "  # Standard access (no MFA required)" -ForegroundColor White
Write-Host "  aws s3 ls --profile soa-dev" -ForegroundColor Gray
Write-Host "  aws s3 ls --profile soa-prod" -ForegroundColor Gray
Write-Host ""
Write-Host "  # MFA-enabled access (higher security)" -ForegroundColor White
Write-Host "  aws s3 ls --profile soa-dev-mfa" -ForegroundColor Gray
Write-Host "  aws s3 ls --profile soa-prod-mfa" -ForegroundColor Gray

Write-Host ""
Write-Host "🎉 Setup complete! Your SOA Platform profiles are ready to use." -ForegroundColor Green