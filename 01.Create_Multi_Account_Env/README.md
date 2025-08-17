# AWS Multi-Account Organization với SOA Platform

## Tổng quan

Template CloudFormation này tạo ra một **AWS Organizations** với 2 member accounts cho SOA Platform:
- **soa-platform-dev**: Development environment
- **soa-platform-prod**: Production environment

Account hiện tại sẽ trở thành **Management Account** để quản lý toàn bộ organization.

## Kiến trúc

```
┌─────────────────────────────────────────────────────────────────┐
│                    AWS Organization                              │
├─────────────────────────────────────────────────────────────────┤
│  Management Account (Account hiện tại)                         │
│  ├── Cross-Account Role cho Dev                                 │
│  ├── Cross-Account Role cho Prod                               │
│  └── Organization Admin Permissions                            │
├─────────────────────────────────────────────────────────────────┤
│  soa-platform-dev Account                                      │
│  ├── OrganizationAccountAccessRole                             │
│  └── Development Resources                                      │
├─────────────────────────────────────────────────────────────────┤
│  soa-platform-prod Account                                     │
│  ├── OrganizationAccountAccessRole                             │
│  └── Production Resources                                       │
└─────────────────────────────────────────────────────────────────┘
```

## Yêu cầu trước khi triển khai

### 1. Quyền IAM cần thiết
Account hiện tại cần có các quyền:
```json
{
    "Version": "2012-10-17",
    "Statement": [
        {
            "Effect": "Allow",
            "Action": [
                "organizations:CreateOrganization",
                "organizations:CreateAccount",
                "organizations:DescribeOrganization",
                "organizations:DescribeCreateAccountStatus",
                "iam:CreateRole",
                "iam:AttachRolePolicy",
                "iam:PutRolePolicy"
            ],
            "Resource": "*"
        }
    ]
}
```

### 2. Email addresses
- Phải có 2 email addresses **duy nhất** chưa được sử dụng cho AWS accounts
- Không thể sử dụng email đã có sẵn trong AWS
- Khuyến nghị dùng email aliases: `your-email+dev@domain.com`, `your-email+prod@domain.com`

### 3. Billing consideration
- Account hiện tại sẽ chịu trách nhiệm thanh toán cho tất cả member accounts
- Member accounts sẽ có consolidated billing

## Cách triển khai

### Bước 1: Chuẩn bị parameters
Chỉnh sửa các email addresses trong template hoặc truyền qua parameters:

```bash
# Tạo parameter file
cat > parameters.json << EOF
[
    {
        "ParameterKey": "DevAccountEmail",
        "ParameterValue": "soa-dev@yourcompany.com"
    },
    {
        "ParameterKey": "ProdAccountEmail", 
        "ParameterValue": "soa-prod@yourcompany.com"
    }
]
EOF
```

### Bước 2: Deploy CloudFormation stack
```bash
# Deploy stack
aws cloudformation create-stack \
    --stack-name soa-multi-account-org \
    --template-body file://multi-account-organization.yaml \
    --parameters file://parameters.json \
    --capabilities CAPABILITY_NAMED_IAM

# window thì dùng command sau 
$env:AWS_CLI_FILE_ENCODING = "UTF-8"; aws cloudformation create-stack --stack-name soa-multi-account-org --template-body file://multi-account-organization.yaml --parameters file://parameters.json --capabilities CAPABILITY_NAMED_IAM

# Theo dõi quá trình tạo stack
aws cloudformation describe-stack-events --stack-name soa-multi-account-org
aws cloudformation wait stack-create-complete \
    --stack-name soa-multi-account-org

# window
aws cloudformation describe-stack-events --stack-name soa-multi-account-org
aws cloudformation wait stack-create-complete --stack-name soa-multi-account-org

# Xem kết quả
aws cloudformation describe-stacks \
    --stack-name soa-multi-account-org \
    --query 'Stacks[0].Outputs'
```

### Bước 3: Verify tạo thành công
```bash
# Kiểm tra Organization
aws organizations describe-organization

# Liệt kê accounts
aws organizations list-accounts

# Kiểm tra status tạo accounts
aws organizations list-create-account-status
```

## Sử dụng Cross-Account Access 

### Assume role vào Development Account (thủ công)
```bash
# Lấy credentials cho Dev account
aws sts assume-role \
    --role-arn "arn:aws:iam::DEV_ACCOUNT_ID:role/OrganizationAccountAccessRole" \
    --role-session-name "DevSession"

# Hoặc sử dụng AWS CLI profiles
aws configure set role_arn arn:aws:iam::DEV_ACCOUNT_ID:role/OrganizationAccountAccessRole --profile dev
aws configure set source_profile default --profile dev
aws s3 ls --profile dev
```

### Assume role vào Production Account
```bash
# Lấy credentials cho Prod account  
aws sts assume-role \
    --role-arn "arn:aws:iam::PROD_ACCOUNT_ID:role/OrganizationAccountAccessRole" \
    --role-session-name "ProdSession"
```

### Sử dụng với AWS Console
1. Đăng nhập vào Management Account
2. Click **Switch Role** ở góc phải trên
3. Nhập:
   - **Account ID**: ID của target account (Dev hoặc Prod)
   - **Role**: `OrganizationAccountAccessRole`
   - **Display Name**: Tên hiển thị (ví dụ: "SOA Dev")

## 🛠️ Scripts tự động hóa

### Script tạo AWS CLI profiles

#### Linux/macOS
```bash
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
```

#### Windows PowerShell
```powershell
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
```

### Run
- Script sẽ config profile tương ứng với từng account
- Example run : 
```
aws s3 ls --profile soa-dev
```

## Cấu hình Identity Center (Optional)

Để sử dụng SSO thay vì assume role thủ công:

### 1. Enable Identity Center
```bash
# Bật Identity Center trong Management Account
aws sso-admin create-instance --name "SOA-Platform-SSO"
```

### 2. Tạo Permission Sets
```bash
# Tạo Permission Set với Admin access
aws sso-admin create-permission-set \
    --instance-arn "arn:aws:sso:::instance/ssoins-xxxxxxxxx" \
    --name "SOAAdministratorAccess" \
    --description "Full admin access for SOA Platform"
```

### 3. Assign users/groups to accounts
- Sử dụng AWS Console hoặc CLI để assign users tới accounts
- Tạo groups như "SOA-Developers", "SOA-Admins"

## Bảo mật Best Practices

### 1. MFA Requirement
Cross-account roles yêu cầu MFA:
```json
{
    "Condition": {
        "Bool": {
            "aws:MultiFactorAuthPresent": "true"
        }
    }
}
```

### 2. Service Control Policies (SCPs)
Tạo SCPs để giới hạn quyền của member accounts:
```bash
# Tạo SCP deny dangerous actions
aws organizations create-policy \
    --name "DenyDangerousActions" \
    --description "Prevent dangerous actions" \
    --type "SERVICE_CONTROL_POLICY" \
    --content file://deny-policy.json
```

### 3. CloudTrail
Enable CloudTrail ở organization level:
```bash
# Tạo organization trail
aws cloudtrail create-trail \
    --name "soa-org-trail" \
    --s3-bucket-name "soa-cloudtrail-bucket" \
    --is-organization-trail
```

## Troubleshooting

### Lỗi thường gặp

#### 1. "Email already exists"
```
InvalidParameterException: The email address xxx@domain.com is already associated with an account
```
**Giải pháp**: Sử dụng email khác hoặc email alias

#### 2. "Organization creation limit exceeded"
```
LimitExceededException: This account has reached the limit for creating organizations
```
**Giải pháp**: Chỉ có thể tạo 1 organization per account

#### 3. "Account creation timeout"
```
Account creation is taking longer than expected
```
**Giải pháp**: Đợi và kiểm tra status bằng `describe-create-account-status`

### Kiểm tra logs
```bash
# Xem CloudFormation events
aws cloudformation describe-stack-events \
    --stack-name soa-multi-account-org

# Xem Organization events trong CloudTrail
aws logs filter-log-events \
    --log-group-name /aws/cloudtrail \
    --filter-pattern "organizations"
```

## Cleanup

### Xóa stack (Cẩn thận!)
```bash
# Lưu ý: Organization và Accounts sẽ được giữ lại do DeletionPolicy: Retain
aws cloudformation delete-stack \
    --stack-name soa-multi-account-org
```

### Xóa Organization hoàn toàn
```bash
# 1. Xóa tất cả member accounts trước
aws organizations remove-account-from-organization \
    --account-id ACCOUNT_ID

# 2. Xóa organization
aws organizations delete-organization
```

## Tài liệu tham khảo

- [AWS Organizations User Guide](https://docs.aws.amazon.com/organizations/latest/userguide/)
- [CloudFormation Organizations Resources](https://docs.aws.amazon.com/AWSCloudFormation/latest/TemplateReference/AWS_Organizations.html)
- [Cross-Account IAM Roles](https://docs.aws.amazon.com/IAM/latest/UserGuide/tutorial_cross-account-with-roles.html)
- [Identity Center Documentation](https://docs.aws.amazon.com/singlesignon/latest/userguide/)

## Liên hệ

Nếu có vấn đề hoặc câu hỏi, vui lòng:
- Tạo issue trong repository
- Liên hệ team SOA Platform
- Tham khảo AWS Support