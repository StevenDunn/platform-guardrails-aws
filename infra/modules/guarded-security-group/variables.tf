variable "name" {
  description = "Name of the guarded security group (3-64 characters)."
  type        = string

  validation {
    condition     = length(trimspace(var.name)) >= 3 && length(trimspace(var.name)) <= 64
    error_message = "name must be between 3 and 64 characters."
  }
}

variable "description" {
  description = "Non-empty description explaining the security group's purpose (CIS/Checkov CKV_AWS_23)."
  type        = string

  validation {
    condition     = length(trimspace(var.description)) > 0
    error_message = "description must be non-empty."
  }
}

variable "vpc_id" {
  description = "ID of the VPC where the security group is created."
  type        = string

  validation {
    condition     = can(regex("^vpc-[0-9a-f]+$", var.vpc_id))
    error_message = "vpc_id must be a valid AWS VPC ID (e.g., vpc-0123456789abcdef0)."
  }
}

variable "allow_public_web_ingress" {
  description = "Fail-closed default (false) blocks 0.0.0.0/0 and ::/0 on ALL ports. Setting true permits public CIDRs exclusively on TCP port 80 or 443."
  type        = bool
  default     = false
  nullable    = false
}

variable "ingress_rules" {
  description = "Map of standalone ingress rules keyed by rule name. Supports CIDR, SG-to-SG, and prefix-list sources with strict public-exposure validations."
  type = map(object({
    description                  = string
    ip_protocol                  = string
    from_port                    = optional(number)
    to_port                      = optional(number)
    cidr_ipv4                    = optional(string)
    cidr_ipv6                    = optional(string)
    referenced_security_group_id = optional(string)
    prefix_list_id               = optional(string)
  }))
  default  = {}
  nullable = false

  validation {
    condition = alltrue([
      for r in values(var.ingress_rules) :
      length(trimspace(r.description)) > 0 &&
      contains(["tcp", "udp", "icmp", "icmpv6", "-1"], r.ip_protocol) &&
      length([
        for v in [r.cidr_ipv4, r.cidr_ipv6, r.referenced_security_group_id, r.prefix_list_id] :
        v if v != null && v != ""
      ]) == 1 &&
      (
        r.ip_protocol == "-1"
        ? (r.from_port == null && r.to_port == null)
        : (r.from_port == null || r.to_port == null ? false : r.from_port <= r.to_port)
      )
    ])
    error_message = "Each ingress rule must have a non-empty description, valid ip_protocol, exactly one source (cidr_ipv4, cidr_ipv6, referenced_security_group_id, or prefix_list_id), and valid ports."
  }

  validation {
    condition = alltrue([
      for r in values(var.ingress_rules) :
      !(r.cidr_ipv4 == "0.0.0.0/0" || r.cidr_ipv6 == "::/0") ? true : (
        r.ip_protocol == "-1" || r.from_port == null || r.to_port == null ? false : alltrue([
          for p in [22, 3389, 5432, 6379, 3306, 27017] :
          !(r.from_port <= p && p <= r.to_port)
        ])
      )
    ])
    error_message = "Public CIDRs (0.0.0.0/0 or ::/0) are never permitted for all-protocol (-1) or management/data ports (22, 3389, 5432, 6379, 3306, 27017)."
  }

  validation {
    condition = alltrue([
      for r in values(var.ingress_rules) :
      !(r.cidr_ipv4 == "0.0.0.0/0" || r.cidr_ipv6 == "::/0") ? true : (
        r.from_port == null || r.to_port == null ? false : (
          var.allow_public_web_ingress &&
          r.ip_protocol == "tcp" &&
          r.from_port == r.to_port &&
          contains([80, 443], r.from_port)
        )
      )
    ])
    error_message = "Public CIDRs (0.0.0.0/0 or ::/0) are blocked by default; set allow_public_web_ingress = true to permit TCP port 80 or 443 only."
  }
}

variable "egress_rules" {
  description = "Map of explicit standalone egress rules keyed by rule name (no implicit allow-all egress is added)."
  type = map(object({
    description                  = string
    ip_protocol                  = string
    from_port                    = optional(number)
    to_port                      = optional(number)
    cidr_ipv4                    = optional(string)
    cidr_ipv6                    = optional(string)
    referenced_security_group_id = optional(string)
    prefix_list_id               = optional(string)
  }))
  default  = {}
  nullable = false

  validation {
    condition = alltrue([
      for r in values(var.egress_rules) :
      length(trimspace(r.description)) > 0 &&
      contains(["tcp", "udp", "icmp", "icmpv6", "-1"], r.ip_protocol) &&
      length([
        for v in [r.cidr_ipv4, r.cidr_ipv6, r.referenced_security_group_id, r.prefix_list_id] :
        v if v != null && v != ""
      ]) == 1 &&
      (
        r.ip_protocol == "-1"
        ? (r.from_port == null && r.to_port == null)
        : (r.from_port == null || r.to_port == null ? false : r.from_port <= r.to_port)
      )
    ])
    error_message = "Each egress rule must have a non-empty description, valid ip_protocol, exactly one destination (cidr_ipv4, cidr_ipv6, referenced_security_group_id, or prefix_list_id), and valid ports."
  }
}

variable "tags" {
  description = "Additional tags applied to the security group and its rules."
  type        = map(string)
  default     = {}
  nullable    = false
}
