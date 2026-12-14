output "app_url" {
  description = "Open this in a browser after apply (wait 3-5 minutes for instances to boot)"
  value       = "http://${module.web.alb_dns_name}"
}

output "vpc_id" {
  value = module.vpc.vpc_id
}

output "db_endpoint" {
  value = module.database.address
}
