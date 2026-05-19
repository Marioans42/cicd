aws cognito-idp admin-create-user `
  --user-pool-id eu-west-3_GpeotmP6A `
  --username marioans42@gmail.com `
  --user-attributes Name=email,Value=marioans42@gmail.com Name=email_verified,Value=true `
  --temporary-password "Temp1234!" `
  --region eu-west-3 `
  --no-verify-ssl

aws cognito-idp admin-set-user-password `
  --user-pool-id eu-west-3_GpeotmP6A `
  --username marioans42@gmail.com `
  --password "Temp1234!" `
  --permanent `
  --region eu-west-3 `
  --no-verify-ssl
