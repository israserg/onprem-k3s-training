variable "name"          { type = string }
variable "image"         { type = string }
variable "machine_type"  { type = string }
variable "subnetwork_id" { type = string }
variable "ssh_user"      { type = string }
variable "ssh_key"       { type = string }
variable "boot_disk_type" {
    type = string
    default = "pd-balanced"
}
variable "boot_disk_size" {
    type = number
    default = 30
}
