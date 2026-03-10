variable "aws_region" {
  description = "AWS region"
  type        = string
  default     = "eu-west-1"
}

variable "cluster_name" {
  description = "Name of the EKS cluster"
  type        = string
  default     = "sandbox-istio-eks"
}

variable "cluster_version" {
  description = "Kubernetes version"
  type        = string
  default     = "1.33"
}

variable "environment" {
  description = "Environment name"
  type        = string
  default     = "sandbox"
}

variable "domain_name" {
  description = "Domain name for Route53 (leave empty to skip DNS configuration)"
  type        = string
  default     = ""
}

variable "app_subdomain" {
  description = "Subdomain for the application (e.g., 'app' will create app.yourdomain.com)"
  type        = string
  default     = "app"
}

variable "acm_certificate_arn" {
  description = "ARN of the ACM certificate for ALB HTTPS listener. If empty, generate a self-signed certificate and import it into ACM (see README)."
  type        = string
  default     = ""
}
