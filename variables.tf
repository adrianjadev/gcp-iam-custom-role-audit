variable "project_id" {
  description = "The Google Cloud Project ID where the custom role and IAM binding will be created."
  type        = string
}

variable "role_id" {
  description = "Unique identifier for the custom IAM role within the project."
  type        = string
  default     = "CustomRole"

  validation {
    condition     = can(regex("^[a-zA-Z0-9_.]{3,64}$", var.role_id))
    error_message = "role_id must be 3-64 characters and contain only letters, numbers, underscores, or periods."
  }
}

variable "role_title" {
  description = "Human-readable title for the custom IAM role."
  type        = string
  default     = "Audit Team Reviewer"
}

variable "role_description" {
  description = "Description explaining the purpose and scope of the custom IAM role."
  type        = string
  default     = "Custom role, allowing the audit team to conduct its review activities. This role grants read-only access to Firebase database resources."
}

variable "role_stage" {
  description = "Launch stage of the custom IAM role (ALPHA, BETA, GA, DEPRECATED, DISABLED, EAP)."
  type        = string
  default     = "GA"

  validation {
    condition     = contains(["ALPHA", "BETA", "GA", "DEPRECATED", "DISABLED", "EAP"], var.role_stage)
    error_message = "role_stage must be one of: ALPHA, BETA, GA, DEPRECATED, DISABLED, EAP."
  }
}

variable "role_permissions" {
  description = "List of least-privilege IAM permissions assigned to the custom role."
  type        = list(string)
  default = [
    "firebase.clients.list",
    "firebasedatabase.instances.list",
  ]

  validation {
    condition     = length(var.role_permissions) > 0
    error_message = "At least one permission must be specified for a custom role."
  }
}

variable "auditor_member" {
  description = "IAM principal to grant the custom role to (e.g., user:auditor@example.com or group:auditors@example.com)."
  type        = string

  validation {
    condition     = can(regex("^(user|serviceAccount|group|domain):", var.auditor_member))
    error_message = "auditor_member must include a valid IAM principal prefix (user:, serviceAccount:, group:, or domain:)."
  }
}