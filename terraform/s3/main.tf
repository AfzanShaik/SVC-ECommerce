resource "aws_s3_bucket" "storefront" {
  bucket = var.bucket_name
}

resource "aws_s3_bucket_public_access_block" "storefront" {
  bucket                  = aws_s3_bucket.storefront.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_policy" "storefront" {
  bucket = aws_s3_bucket.storefront.id
  policy = var.bucket_policy

  depends_on = [aws_s3_bucket_public_access_block.storefront]
}

variable "bucket_name" {
  type = string
}

variable "bucket_policy" {
  description = "JSON resource policy for the private bucket."
  type        = string
}

# Only the bucket itself is needed to create the distribution.
output "name" {
  value = aws_s3_bucket.storefront.bucket
}

output "arn" {
  value = aws_s3_bucket.storefront.arn
}

output "regional_domain_name" {
  value = aws_s3_bucket.storefront.bucket_regional_domain_name
}
