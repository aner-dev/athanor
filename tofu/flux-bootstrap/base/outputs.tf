# tofu/flux-bootstrap/outputs.tf
output "bootstrap_status" {
  value       = "Flux Operator successfully deployed. Steady-state reconciliation handed off to Flux."
  description = "Status message confirming execution of the bootstrap phase."
}
