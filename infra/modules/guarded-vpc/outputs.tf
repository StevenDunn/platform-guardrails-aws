output "vpc_id" {
  description = "ID of the guarded VPC."
  value       = aws_vpc.this.id
}

output "vpc_cidr_block" {
  description = "Primary IPv4 CIDR block of the guarded VPC."
  value       = aws_vpc.this.cidr_block
}

output "public_subnet_ids" {
  description = "Ordered list of public subnet IDs."
  value       = aws_subnet.public[*].id
}

output "private_app_subnet_ids" {
  description = "Ordered list of private application subnet IDs."
  value       = aws_subnet.private_app[*].id
}

output "private_data_subnet_ids" {
  description = "Ordered list of isolated private data subnet IDs."
  value       = aws_subnet.private_data[*].id
}

output "public_route_table_id" {
  description = "ID of the public route table."
  value       = aws_route_table.public.id
}

output "private_app_route_table_ids" {
  description = "List of private application route table IDs."
  value       = aws_route_table.private_app[*].id
}

output "private_data_route_table_id" {
  description = "ID of the isolated private data route table."
  value       = aws_route_table.private_data.id
}

output "db_subnet_group_name" {
  description = "Name of the private data DB subnet group (empty string when create_db_subnet_group is false)."
  value       = var.create_db_subnet_group ? aws_db_subnet_group.this[0].name : ""
}

output "s3_gateway_endpoint_id" {
  description = "ID of the S3 Gateway VPC Endpoint (empty string when disabled)."
  value       = var.enable_s3_gateway_endpoint ? aws_vpc_endpoint.s3[0].id : ""
}

output "dynamodb_gateway_endpoint_id" {
  description = "ID of the DynamoDB Gateway VPC Endpoint (empty string when disabled)."
  value       = var.enable_dynamodb_gateway_endpoint ? aws_vpc_endpoint.dynamodb[0].id : ""
}

output "interface_endpoint_ids" {
  description = "Map of enabled AWS Interface VPC Endpoint service short names to their endpoint IDs."
  value = {
    for svc, ep in aws_vpc_endpoint.interface :
    svc => ep.id
  }
}
