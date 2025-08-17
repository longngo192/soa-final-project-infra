#!/bin/bash
# File: soa-switch.sh

show_help() {
    echo "Usage: source $0 [dev|prod|mgmt|dev-mfa|prod-mfa]"
    echo ""
    echo "Switch between SOA Platform environments:"
    echo "  dev      - Development environment (standard access)"
    echo "  prod     - Production environment (standard access)" 
    echo "  dev-mfa  - Development with MFA-enabled role"
    echo "  prod-mfa - Production with MFA-enabled role"
    echo "  mgmt     - Management account"
    echo ""
    echo "Current environment: ${AWS_PROFILE:-default}"
}

set_environment() {
    case $1 in
        "dev")
            export AWS_PROFILE="soa-dev"
            echo "🔧 Switched to Development environment"
            ;;
        "prod")
            export AWS_PROFILE="soa-prod"
            echo "⚠️  Switched to Production environment"
            echo "🚨 BE CAREFUL! You are now in PRODUCTION!"
            ;;
        "dev-mfa")
            export AWS_PROFILE="soa-dev-mfa"
            echo "🔐 Switched to Development environment (MFA-enabled)"
            ;;
        "prod-mfa")
            export AWS_PROFILE="soa-prod-mfa"
            echo "🔐 ⚠️  Switched to Production environment (MFA-enabled)"
            echo "🚨 BE CAREFUL! You are now in PRODUCTION with MFA!"
            ;;
        "mgmt")
            unset AWS_PROFILE
            echo "🏢 Switched to Management account"
            ;;
        *)
            echo "❌ Invalid environment: $1"
            show_help
            return 1
            ;;
    esac
    
    # Show current identity
    echo "Current identity: $(aws sts get-caller-identity --query 'Arn' --output text 2>/dev/null || echo 'Error getting identity')"
}

if [ $# -eq 0 ]; then
    show_help
else
    set_environment $1
fi