output "custom_role_name" {
  description = "Full resource name of the created custom IAM role."
  value       = google_project_iam_custom_role.audit_team_reviewer.name
}

output "custom_role_id" {
  description = "Short role ID of the created custom IAM role."
  value       = google_project_iam_custom_role.audit_team_reviewer.role_id
}

output "custom_role_stage" {
  description = "Launch stage of the custom IAM role."
  value       = google_project_iam_custom_role.audit_team_reviewer.stage
}

output "granted_permissions" {
  description = "Permissions bundled into the custom IAM role."
  value       = google_project_iam_custom_role.audit_team_reviewer.permissions
}

output "assigned_principal" {
  description = "Principal bound to the custom IAM role."
  value       = google_project_iam_member.audit_team_binding.member
}