# JEDI Infrastructure

This repository holds infrastructure definition and configuration for the [JEDI](https://www.jediholo.net) role-playing clan, which includes Web and Jedi Academy (JKA) hosting.

## Architecture

All resources in this repository are managed by [Terraform](https://www.terraform.io). Workloads are deployed as containers on a [Kubernetes](https://kubernetes.io) cluster using [Helm](https://helm.sh).

The main infrastructure components are:
- DNS records (`dns.tf`)
- JKA servers (`jka.tf`)
- Web hosting (`web.tf`)
- Cloud functions (`functions.tf`)
- Cloud storage buckets for assets and backups (`storage.tf`)
- Uptime checks (`uptime.tf`)

The main underlying provider is currently [OVH](https://www.ovh.com). Some resources are hosted or backed up on [Google Cloud Platform (GCP)](https://cloud.google.com).

## Deployment

### From your computer

For local development and deployment, download and install [Terraform CLI](https://www.terraform.io/downloads.html).

Set the `AWS_ACCESS_KEY_ID` and `AWS_SECRET_ACCESS_KEY` environment variables for S3 backend authentication.

Set the `GOOGLE_CREDENTIALS` environment variable for GCP authentication or use `gcloud auth application-default login`.

Create a `terraform.tfvars` file to customize sensitive variables marked as `"toComplete"` in `terraform.auto.tfvars`. See `variables.tf` for more information.

When done, you may execute the following commands in this repository:
```
# Download plugins and current state
terraform init

# Preview infrastructure changes
terraform plan

# Apply infrastructure changes
terraform apply
```

### From GitHub Actions

Pull requests to `master` run a Terraform plan (fork PRs are skipped). Pushes to `master` run plan and apply after approval through the `prod` GitHub environment. Runs are serialized: a newer pending push replaces an older pending push, without cancelling the running workflow.

Prerequisites :

- Configure the `prod` environment with required reviewers.
- Add repository secrets `AWS_ACCESS_KEY_ID`, `AWS_SECRET_ACCESS_KEY`, and `GOOGLE_CREDENTIALS`.
- Store `terraform.tfvars` in the state bucket.

## Credits

- **Lead developer:** Fabien Crespel (a.k.a. Soh Raun)
