#!/bin/bash
# File: setup-soa-profiles.sh

echo "🚀 Setting up SOA Platform AWS profiles..."

STACK_NAME="soa-multi-account-org"

# Kiểm tra stack tồn tại
if ! aws cloudformation describe-stacks --stack-name "$STACK_NAME" &>/dev/null; then
    echo "❌ CloudFormation stack '$STACK_NAME' not found!"
    exit 1
fi

# Lấy Account IDs từ CloudFormation outputs
echo "📋 Getting account IDs from CloudFormation..."
DEV_ACCOUNT_ID=$(aws cloudformation describe-stacks \
    --stack-name "$STACK_NAME" \
    --query 'Stacks[0].Outputs[?OutputKey==`DevelopmentAccountId`].OutputValue' \
    --output text)

PROD_ACCOUNT_ID=$(aws cloudformation describe-stacks \
    --stack-name "$STACK_NAME" \
    --query 'Stacks[0].Outputs[?OutputKey==`ProductionAccountId`].OutputValue' \
    --output text)

MGMT_ACCOUNT_ID=$(aws sts get-caller-identity --query 'Account' --output text)

echo "Account IDs:"
echo "  Management: $MGMT_ACCOUNT_ID"
echo "  Development: $DEV_ACCOUNT_ID" 
echo "  Production: $PROD_ACCOUNT_ID"

# Tạo profiles cho Organization roles
echo "🔧 Creating organization access profiles..."
aws configure set role_arn "arn:aws:iam::${DEV_ACCOUNT_ID}:role/OrganizationAccountAccessRole" --profile soa-dev
aws configure set source_profile default --profile soa-dev
aws configure set role_session_name "SOADevSession" --profile soa-dev
aws configure set region us-east-1 --profile soa-dev

aws configure set role_arn "arn:aws:iam::${PROD_ACCOUNT_ID}:role/OrganizationAccountAccessRole" --profile soa-prod
aws configure set source_profile default --profile soa-prod
aws configure set role_session_name "SOAProdSession" --profile soa-prod
aws configure set region us-east-1 --profile soa-prod

# Tạo profiles cho Cross-Account roles (MFA)
echo "🔐 Creating MFA-enabled cross-account profiles..."
DEV_CROSS_ROLE=$(aws cloudformation describe-stacks \
    --stack-name "$STACK_NAME" \
    --query 'Stacks[0].Outputs[?OutputKey==`CrossAccountRoleDevArn`].OutputValue' \
    --output text)

PROD_CROSS_ROLE=$(aws cloudformation describe-stacks \
    --stack-name "$STACK_NAME" \
    --query 'Stacks[0].Outputs[?OutputKey==`CrossAccountRoleProdArn`].OutputValue' \
    --output text)

aws configure set role_arn "$DEV_CROSS_ROLE" --profile soa-dev-mfa
aws configure set source_profile default --profile soa-dev-mfa
aws configure set role_session_name "SOADevMFASession" --profile soa-dev-mfa
aws configure set region us-east-1 --profile soa-dev-mfa

aws configure set role_arn "$PROD_CROSS_ROLE" --profile soa-prod-mfa
aws configure set source_profile default --profile soa-prod-mfa
aws configure set role_session_name "SOAProdMFASession" --profile soa-prod-mfa
aws configure set region us-east-1 --profile soa-prod-mfa

echo ""
echo "✅ All profiles created successfully!"
echo ""
echo "Usage examples:"
echo "  # Standard access (no MFA required)"
echo "  aws s3 ls --profile soa-dev"
echo "  aws s3 ls --profile soa-prod"
echo ""
echo "  # MFA-enabled access (higher security)"
echo "  aws s3 ls --profile soa-dev-mfa"
echo "  aws s3 ls --profile soa-prod-mfa"
echo ""

# Test profiles
echo "🧪 Testing profiles..."
for profile in soa-dev soa-prod; do
    echo "Testing $profile profile:"
    if aws sts get-caller-identity --profile $profile &>/dev/null; then
        echo "  ✅ $profile profile working"
    else
        echo "  ❌ $profile profile failed"
    fi
done

echo ""
echo "🎉 Setup complete! Your SOA Platform profiles are ready to use."