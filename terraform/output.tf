output "github_role_arns" {
  description = "Role ARNs for the GitHub Actions plan and apply repository variables."
  value       = module.iam.role_arns
}

output "storefront_bucket" {
  value = module.s3.name
}

output "storefront_url" {
  value = "https://${module.cloudfront.domain_name}"
}

output "distribution_id" {
  value = module.cloudfront.id
}

output "cloudfront_plan" {
  value = module.pricing_plan_manager.plan
}
