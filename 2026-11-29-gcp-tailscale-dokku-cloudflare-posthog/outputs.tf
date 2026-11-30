# expose VM connection details from the shared deployment root for manual 1Password SSH bookmarks
output "vm_connections" {
  description = "Connection details for the application and external agent VMs"
  value       = module.gcp.vm_connections
}
