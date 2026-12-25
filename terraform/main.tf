module "iam" {
  source = "./iam"

  roles         = local.github_roles
  actor_id      = local.github_owner_id
  repository_id = local.github_repo_id
}

module "s3" {
  source = "./s3"

  bucket_name   = local.bucket_name
  bucket_policy = local.iam_policies.storefront_bucket
}

module "wafv2" {
  source    = "./wafv2"
  providers = { aws = aws.global }

  name = local.storefront
}

module "cloudfront" {
  source = "./cloudfront"

  name               = local.storefront
  origin_domain_name = module.s3.regional_domain_name
  web_acl_arn        = module.wafv2.arn
}

module "pricing_plan_manager" {
  source    = "./pricing_plan_manager"
  providers = { aws = aws.global }

  distribution_arn = module.cloudfront.arn
  web_acl_arn      = module.wafv2.arn
}
