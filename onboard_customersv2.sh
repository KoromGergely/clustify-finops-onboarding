 customersv2 · SH
#!/bin/bash
# Clustify - Automated AWS Onboarding Script V2 (Webhook enabled)
# Futtasd ezt az AWS CloudShell-ben!
 
# --- CONFIGURATION ---
TRUSTED_ACCOUNT_ID="886682668735"
ROLE_NAME="ClustifyOptimizerRole"
STACK_NAME="ClustifyOnboarding"
WEBHOOK_URL="https://app.clustify.hu/bff/finops/webhook/onboarding"
 
# --- PARAMÉTEREK ---
while [[ "$#" -gt 0 ]]; do
    case $1 in
        --webhook) WEBHOOK_URL="$2"; shift ;;
        --name) CUSTOMER_NAME="$2"; shift ;;
    esac
    shift
done
CUSTOMER_NAME="${CUSTOMER_NAME:-unknown}"
 
EXTERNAL_ID=$(cat /dev/urandom | tr -dc 'a-zA-Z0-9' | fold -w 16 | head -n 1)
 
echo "----------------------------------------------------"
echo "🚀 Clustify AWS Onboarding V2 elindítva..."
echo "----------------------------------------------------"
 
cat <<'EOF' > clustify-role.yaml
AWSTemplateFormatVersion: '2010-09-09'
Description: 'Clustify FinOps: Role a koltsegoptimalizalashoz.'
Parameters:
  TrustedAccountID:
    Type: String
  RoleName:
    Type: String
  ExternalID:
    Type: String
Resources:
  CrossAccountRole:
    Type: 'AWS::IAM::Role'
    Properties:
      RoleName: !Ref RoleName
      AssumeRolePolicyDocument:
        Version: '2012-10-17'
        Statement:
          - Effect: Allow
            Principal:
              AWS: !Sub 'arn:aws:iam::${TrustedAccountID}:root'
            Action: 'sts:AssumeRole'
            Condition:
              StringEquals:
                'sts:ExternalId': !Ref ExternalID
      ManagedPolicyArns:
        - 'arn:aws:iam::aws:policy/ReadOnlyAccess'
        - 'arn:aws:iam::aws:policy/job-function/Billing'
Outputs:
  RoleArn:
    Value: !GetAtt CrossAccountRole.Arn
EOF
 
echo "📦 CloudFormation Stack létrehozása..."
aws cloudformation deploy \
  --stack-name "$STACK_NAME" \
  --template-file clustify-role.yaml \
  --parameter-overrides TrustedAccountID="$TRUSTED_ACCOUNT_ID" RoleName="$ROLE_NAME" ExternalID="$EXTERNAL_ID" \
  --capabilities CAPABILITY_NAMED_IAM
 
if [ $? -eq 0 ]; then
    ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)
 
    JSON_PAYLOAD=$(cat <<JSONEOF
{
  "name": "$CUSTOMER_NAME",
  "account_id": "$ACCOUNT_ID",
  "role_name": "$ROLE_NAME",
  "external_id": "$EXTERNAL_ID"
}
JSONEOF
)
    echo ""
    echo "✅ A hozzáférés létrejött."
    echo "📡 Adatok küldése a Clustify központba..."
 
    if curl -s -f -X POST -H "Content-Type: application/json" -d "$JSON_PAYLOAD" "$WEBHOOK_URL"; then
        echo "----------------------------------------------------"
        echo "🎉 SIKER! Az adatok automatikusan regisztrálva lettek."
        echo "A Clustify csapata hamarosan jelentkezik!"
    else
        echo "----------------------------------------------------"
        echo "⚠️  Az adatok automatikus küldése nem sikerült."
        echo "Kérlek küldd el manuálisan ezt a blokkot:"
        echo ""
        echo "$JSON_PAYLOAD"
    fi
    echo "----------------------------------------------------"
else
    echo "❌ Hiba történt a telepítés során."
fi
 
rm -f clustify-role.yaml
 
