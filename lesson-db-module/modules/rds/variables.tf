variable "name" {
  description = "Name for the database and related resources. Use 1 to 40 lowercase letters, digits or single hyphens."
  type        = string
  default     = "lesson-db-module"
  validation {
    condition     = length(var.name) <= 40 && can(regex("^[a-z][a-z0-9]*(-[a-z0-9]+)*$", var.name))
    error_message = "Start with a lowercase letter, end with a letter or digit, and use at most 40 characters."
  }
}

variable "vpc_id" {
  description = "ID of the VPC that owns the database subnets."
  type        = string
}

variable "subnet_ids" {
  description = "Private subnet IDs from at least two Availability Zones in vpc_id."
  type        = list(string)
  validation {
    condition     = length(distinct(var.subnet_ids)) >= 2
    error_message = "Provide at least two distinct private subnet IDs in different Availability Zones."
  }
}

variable "allowed_cidrs" {
  description = "IPv4 CIDRs allowed to connect to the database. An empty list blocks inbound connections."
  type        = set(string)
  default     = []
  validation {
    condition = alltrue([
      for cidr in var.allowed_cidrs : can(cidrnetmask(cidr)) && try(tonumber(split("/", cidr)[1]) > 0, false)
    ])
    error_message = "Use specific IPv4 CIDRs with a prefix length between 1 and 32."
  }
}

variable "use_aurora" {
  description = "Create an Aurora PostgreSQL cluster when true. Create a standard RDS instance when false."
  type        = bool
  default     = false
}

variable "engine" {
  description = "Database engine family. Use postgres or mysql for RDS and postgres for Aurora."
  type        = string
  default     = "postgres"
  validation {
    condition     = contains(["postgres", "mysql"], var.engine)
    error_message = "Engine must be postgres or mysql."
  }
}

variable "engine_version" {
  description = "Database engine version. Defaults to PostgreSQL 16 or MySQL 8.4. Set a supported exact version when needed."
  type        = string
  default     = null
  validation {
    condition     = var.engine_version == null ? true : can(regex("^[0-9]+(\\.[0-9]+)*$", var.engine_version))
    error_message = "Use a numeric version such as 16, 16.8 or 8.4."
  }
}

variable "instance_class" {
  description = "Database instance class. Defaults to db.t4g.micro for RDS or db.t4g.medium for Aurora."
  type        = string
  default     = null
}

variable "allocated_storage" {
  description = "Initial storage in GiB for the standard RDS instance."
  type        = number
  default     = 20
}

variable "db_name" {
  description = "Name of the initial database."
  type        = string
  default     = "app"
}

variable "username" {
  description = "Master username. RDS manages the password in AWS Secrets Manager."
  type        = string
  default     = "dbadmin"
}

variable "multi_az" {
  description = "Enable a standby in another Availability Zone for standard RDS. For Aurora use aurora_replica_count."
  type        = bool
  default     = false
}

variable "aurora_replica_count" {
  description = "Number of optional Aurora readers. The cluster always has one initial writer."
  type        = number
  default     = 0
  validation {
    condition     = var.aurora_replica_count >= 0 && var.aurora_replica_count <= 15 && floor(var.aurora_replica_count) == var.aurora_replica_count
    error_message = "Choose a whole number from 0 to 15."
  }
}

variable "backup_retention_period" {
  description = "Number of days to keep automated backups."
  type        = number
  default     = 7
  validation {
    condition     = var.backup_retention_period >= 1 && var.backup_retention_period <= 35 && floor(var.backup_retention_period) == var.backup_retention_period
    error_message = "Choose a whole number from 1 to 35."
  }
}

variable "skip_final_snapshot" {
  description = "Skip the final snapshot when deleting disposable lab data."
  type        = bool
  default     = false
}

variable "parameters" {
  description = "Overrides for the active parameter group. Each entry has a value and an apply method."
  type = map(object({
    value        = string
    apply_method = optional(string, "pending-reboot")
  }))
  default = {}
  validation {
    condition     = alltrue([for parameter in values(var.parameters) : contains(["immediate", "pending-reboot"], parameter.apply_method)])
    error_message = "Apply method must be immediate or pending-reboot."
  }
}
