# Least-Privilege Custom IAM Role for Third-Party Database Audits (GCP + Terraform)

> **Origin & Scenario:** Declarative Infrastructure-as-Code (IaC) implementation of the Google Cloud Cybersecurity lab **"Create a role in Google Cloud IAM"** (*Cymbal Bank* cloud migration scenario).

## Overview

During Cymbal Bank's cloud migration, a database storing sensitive customer billing and invoice data requires a third-party security audit before production deployment. Rather than assigning broad basic roles (`Viewer`, `Editor`, `Owner`) or over-scoped predefined roles, this repository provisions a **least-privilege Custom IAM Role** (`Audit Team Reviewer`) in Google Cloud using Terraform, binds it non-authoritatively to an audit principal, and verifies effective permissions using **Cloud Asset Inventory / Policy Analyzer**.

---

## Architecture & Workflow

### 1. IAM Access Control Model

In Google Cloud, permissions are never attached directly to identities. Instead, granular permissions are bundled into a **Custom Role**, and a project-level **IAM Policy Binding** associates a **Principal** with that role.

```mermaid
flowchart LR
    classDef principal fill:#E8F0FE,stroke:#1A73E8,stroke-width:2px,color:#174EA6
    classDef binding fill:#FEF7E0,stroke:#F9AB00,stroke-width:2px,color:#B06000
    classDef role fill:#E6F4EA,stroke:#1E8E3E,stroke-width:2px,color:#137333
    classDef perm fill:#F3E8FD,stroke:#9334E6,stroke-width:1.5px,color:#681DA8
    classDef target fill:#FCE8E6,stroke:#D93025,stroke-width:2px,color:#A50E0E
    classDef audit fill:#E0F7FA,stroke:#00838F,stroke-width:2px,color:#006064

    P["👤 Third-Party Auditor<br/>user:auditor@example.com"]:::principal
    B["🔗 Project IAM Binding<br/>google_project_iam_member<br/>(Non-authoritative)"]:::binding
    R["🛡️ Custom IAM Role<br/>Audit Team Reviewer<br/>ID: CustomRole | Stage: GA"]:::role

    subgraph Perms ["Least-Privilege Permissions"]
        direction TB
        P1["firebase.clients.list"]:::perm
        P2["firebasedatabase.instances.list"]:::perm
    end

    subgraph Project ["GCP Project: Cymbal Bank"]
        direction TB
        DB[("🗄️ Firebase Realtime<br/>Database Instances")]:::target
        PA["🔍 Policy Analyzer<br/>Cloud Asset Inventory"]:::audit
    end

    P -->|"Assigned via"| B
    B -->|"Grants"| R
    R -->|"Contains only"| P1
    R -->|"Contains only"| P2
    P1 -.->|"List clients"| DB
    P2 -.->|"List DB instances"| DB
    PA -.->|"Queries effective<br/>IAM policies"| B
    PA -.->|"Verifies role<br/>permissions"| R
```

### 2. Provisioning & Verification Lifecycle

```mermaid
sequenceDiagram
    autonumber
    actor SecEng as Security Engineer
    participant TF as Terraform CLI
    participant IAM as Google Cloud IAM API
    participant CRM as Resource Manager Policy
    participant CAI as Policy Analyzer (CAI)

    SecEng->>TF: terraform apply
    TF->>IAM: Create Custom Role (projects/{id}/roles/CustomRole)
    Note over IAM: Validates permissions and sets<br/>launch stage = GA
    IAM-->>TF: Role Created (ETag and Unique Name)

    TF->>CRM: Get-Modify-Set IAM Policy (google_project_iam_member)
    Note over CRM: Optimistic concurrency via ETag<br/>Adds non-authoritative member binding
    CRM-->>TF: Policy Updated
    Note over IAM,CRM: IAM eventual consistency:<br/>propagation can take seconds to minutes

    SecEng->>CAI: Analyze IAM Policy by Principal
    CAI->>CRM: Inspect project policy and role definitions
    CAI-->>SecEng: Confirms Audit Team Reviewer<br/>and effective resource permissions
```

---

## What Really Happens Under the Hood

When you click through the Cloud Console in the lab (or run `terraform apply` here), several important distributed-systems mechanics occur behind the scenes:

1. **Predefined Role Decomposition (`roles/firebasedatabase.viewer` $\rightarrow$ 2 Permissions):**
   - Instead of granting the entire `Firebase Realtime Database Viewer` predefined role, the custom role strips access down to two specific control-plane permissions:
     - `firebase.clients.list`
     - `firebasedatabase.instances.list`
   - IAM evaluates every permission strictly as `<service>.<resource>.<verb>`. Any action not explicitly listed in `permissions` is implicitly denied.
2. **Role Launch Stages (`ALPHA`, `BETA`, `GA`):**
   - Setting `stage = "GA"` (*General Availability*) marks the custom role as production-ready and stable, rather than experimental (`ALPHA`) or evolving (`BETA`).
3. **Read-Modify-Write Policy Concurrency (ETags):**
   - A project's IAM allow-policy is stored as a single policy document managed by the Cloud Resource Manager API.
   - Terraform's `google_project_iam_member` performs an optimistic-concurrency **get-modify-set** update using the policy's `etag`, appending only the `(role, member)` tuple without overwriting unrelated IAM bindings on the project.
4. **Cloud Asset Inventory Graph Analysis (Policy Analyzer):**
   - Policy Analyzer does not just inspect raw IAM JSON on a single resource—it queries **Cloud Asset Inventory (CAI)** to evaluate effective access across the resource hierarchy, resolving custom role definitions and optionally expanding child resources (`--expand-resources`).

---

## Core Challenges & Operational Considerations

| Challenge | Why It Happens | How This Repo / Production Best Practice Addresses It |
| :--- | :--- | :--- |
| **1. Authoritative vs. Non-Authoritative IAM in Terraform** | Using `google_project_iam_policy` overwrites **every** IAM binding in the project (risking lockout), while `google_project_iam_binding` overwrites all other principals for that role. | Uses `google_project_iam_member`, which safely manages a single principal-role pair additively without disturbing existing project bindings. |
| **2. IAM Propagation Delays (`403` / Policy Update Failures)** | Newly provisioned GCP projects, identities, and custom roles propagate asynchronously across distributed IAM caches (often taking seconds to several minutes). | Terraform retries transient API errors automatically; in CI/CD pipelines, add retry/backoff before running immediate post-apply verification checks. |
| **3. Custom Role Soft-Delete Gotcha on `destroy` / `apply`** | Deleting a GCP custom role places its `role_id` (e.g., `CustomRole`) into a **pending-deletion (soft-delete) state** rather than freeing it immediately. Re-creating the same `role_id` right after `terraform destroy` causes `409 Already Exists`. | Documented in cleanup steps; for ephemeral test environments, either use a randomized suffix on `role_id` or `gcloud iam roles undelete` before re-importing. |
| **4. Control-Plane vs. Data-Plane Scope** | `firebase.clients.list` and `firebasedatabase.instances.list` allow listing Firebase clients and RTDB instances, **not** necessarily reading arbitrary RTDB records (which are also governed by Firebase Security Rules and data-plane permissions). | Clearly scope audit requirements early: verify whether auditors need metadata inventory only, or data-plane read access as well. |
| **5. Static User Bindings vs. Ephemeral Access** | Binding IAM directly to individual user emails creates orphaned privileges when an audit ends. | Parameterized `auditor_member` to support `group:...` principals, and included an optional `condition` block pattern for time-bound access (`request.time < timestamp(...)`). |

---

## Prerequisites

- [Terraform](https://developer.hashicorp.com/terraform/downloads) `>= 1.5.0`
- [Google Cloud CLI (`gcloud`)](https://cloud.google.com/sdk/docs/install) authenticated (`gcloud auth application-default login`)
- Target GCP project with the following APIs enabled:
  - `iam.googleapis.com`
  - `cloudresourcemanager.googleapis.com`
  - `cloudasset.googleapis.com` *(required for Policy Analyzer / `gcloud asset analyze-iam-policy` verification)*
- Caller permissions: `roles/iam.roleAdmin` and `roles/resourcemanager.projectIamAdmin` (or `roles/owner` in a sandbox)

---

## Usage

### 1. Configure Variables

Copy the example variables file and set your project ID and auditor principal:

```bash
cp terraform.tfvars.example terraform.tfvars
```

Edit `terraform.tfvars`:

```hcl
project_id     = "your-gcp-project-id"
auditor_member = "user:auditor@example.com"
```

### 2. Initialize, Plan, and Apply

```bash
terraform init
terraform plan
terraform apply
```

### 3. Verify with Policy Analyzer (`gcloud`)

Run the verification script (mirrors **Task 3: Verify the role** via Cloud Asset Inventory):

```bash
chmod +x scripts/verify_iam.sh
./scripts/verify_iam.sh "your-gcp-project-id" "CustomRole" "user:auditor@example.com"
```

---

## Cleanup

To remove the IAM binding and soft-delete the custom role:

```bash
terraform destroy
```

> **Note:** Because Google Cloud retains deleted custom roles in a pending-deletion window before permanent purge, running `terraform apply` immediately after `terraform destroy` with the same `role_id` will fail unless you either pick a new `role_id` or restore it with `gcloud iam roles undelete CustomRole --project=<PROJECT_ID>`.