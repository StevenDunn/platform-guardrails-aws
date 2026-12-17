variable "bucket_name" {
  description = "Globally unique name for the guarded S3 bucket."
  type        = string
}

variable "tags" {
  description = "Tags applied to the S3 bucket and supporting resources."
  type        = map(string)
  default     = {}
}