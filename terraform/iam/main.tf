resource "aws_iam_openid_connect_provider" "github" {
  url            = "https://token.actions.githubusercontent.com"
  client_id_list = ["sts.amazonaws.com"]
}

resource "aws_iam_role" "github" {
  for_each = var.roles
  name     = each.value.name

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Federated = aws_iam_openid_connect_provider.github.arn }
      Action    = "sts:AssumeRoleWithWebIdentity"
      Condition = {
        StringEquals = {
          "token.actions.githubusercontent.com:aud"           = "sts.amazonaws.com"
          "token.actions.githubusercontent.com:actor_id"      = var.actor_id
          "token.actions.githubusercontent.com:repository_id" = var.repository_id
        }
        StringLike = {
          "token.actions.githubusercontent.com:sub" = each.value.subjects
        }
      }
    }]
  })
}

resource "aws_iam_role_policy" "terraform" {
  for_each = var.roles
  name     = "terraform-${each.key}"
  role     = aws_iam_role.github[each.key].name
  policy   = each.value.policy
}

variable "actor_id" {
  type = string
}

variable "repository_id" {
  type = string
}

variable "roles" {
  description = "IAM role names, allowed GitHub OIDC subjects and permissions."
  type = map(object({
    name     = string
    subjects = list(string)
    policy   = string
  }))
}

output "role_arns" {
  value = { for name, role in aws_iam_role.github : name => role.arn }
}
