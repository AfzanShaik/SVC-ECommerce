variable "project" {
  description = "Project prefix for AWS resource names."
  type        = string

  validation {
    condition     = can(regex("^[a-z0-9]+(-[a-z0-9]+)*$", var.project))
    error_message = "Use lowercase letters, digits and hyphens for the project."
  }
}

variable "environment" {
  description = "Environment name used in tags and resource names."
  type        = string

  validation {
    condition     = can(regex("^[a-z0-9]+(-[a-z0-9]+)*$", var.environment))
    error_message = "Use lowercase letters, digits and hyphens for the environment."
  }
}

variable "region" {
  description = "AWS region for the storefront origin."
  type        = string
}

variable "tags" {
  description = "Additional resource tags. Project, Environment and ManagedBy are set centrally."
  type        = map(string)
  default     = {}
}
