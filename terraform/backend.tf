terraform {
  # The state bucket is maintained outside this configuration.
  backend "s3" {
    bucket       = "svc-ecommerce-tfstate-dd8c6173b9c1"
    key          = "dev/terraform.tfstate"
    region       = "ap-south-1"
    encrypt      = true
    use_lockfile = true
  }
}
