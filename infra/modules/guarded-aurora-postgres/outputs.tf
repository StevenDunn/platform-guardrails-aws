output "cluster_id" {
  description = "Identifier of the Aurora Serverless v2 PostgreSQL cluster."
  value       = aws_rds_cluster.this.id
}

output "cluster_arn" {
  description = "ARN of the Aurora Serverless v2 PostgreSQL cluster."
  value       = aws_rds_cluster.this.arn
}

output "endpoint" {
  description = "Writer endpoint hostname for the Aurora PostgreSQL cluster."
  value       = aws_rds_cluster.this.endpoint
}

output "reader_endpoint" {
  description = "Reader endpoint hostname for the Aurora PostgreSQL cluster."
  value       = aws_rds_cluster.this.reader_endpoint
}

output "port" {
  description = "PostgreSQL port exposed by the Aurora cluster."
  value       = aws_rds_cluster.this.port
}

output "database_name" {
  description = "Initial database name created in the Aurora cluster."
  value       = aws_rds_cluster.this.database_name
}

output "master_user_secret_arn" {
  description = "ARN of the AWS Secrets Manager secret storing the managed master credentials."
  value       = try(aws_rds_cluster.this.master_user_secret[0].secret_arn, "")
}
