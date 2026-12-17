module "tfstate_bucket" {
  source = "../../modules/guarded-s3-bucket"

  bucket_name                            = var.state_bucket_name
  kms_key_arn                            = var.kms_key_arn
  enable_versioning                      = true
  force_destroy                          = false
  abort_incomplete_multipart_upload_days = 7
  noncurrent_version_expiration_days     = var.noncurrent_version_expiration_days
  tags                                   = var.tags
}
