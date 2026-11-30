# Task 1: Create a least-privilege custom role for Cymbal Bank's audit team
resource "google_project_iam_custom_role" "audit_team_reviewer" {
  project     = var.project_id
  role_id     = var.role_id
  title       = var.role_title
  description = var.role_description
  stage       = var.role_stage
  permissions = var.role_permissions
}

# Task 2: Grant the custom role to the auditor principal
# Note: google_project_iam_member is non-authoritative—it adds this binding
# without overwriting existing IAM policies or other principals on the project.
resource "google_project_iam_member" "audit_team_binding" {
  project = var.project_id
  role    = google_project_iam_custom_role.audit_team_reviewer.name
  member  = var.auditor_member

  # Production hardening option: enforce time-bound access for external audits
  # condition {
  #   title       = "Audit window expiration"
  #   description = "Automatically revokes auditor access after the audit window closes."
  #   expression  = "request.time < timestamp(\"2027-01-01T00:00:00Z\")"
  # }
}