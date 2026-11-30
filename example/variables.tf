variable "location" {
  type    = string
  default = "uksouth"
}

variable "resource_group_name" {
  type    = string
  default = "rg-lab-cpp-freshnessterratest"
}

variable "namespace" {
  type    = string
  default = ""
}

variable "costcode" {
  type    = string
  default = ""
}

variable "owner" {
  type    = string
  default = ""
}

variable "application" {
  type    = string
  default = ""
}

variable "attribute" {
  type    = string
  default = ""
}

variable "environment" {
  type    = string
  default = ""
}

variable "type" {
  type    = string
  default = ""
}

variable "version_number" {
  type    = string
  default = ""
}

variable "extra_tags" {
  description = "Extra tags, e.g. to meet a subscription's tagging policy (set TF_VAR_extra_tags)."
  type        = map(string)
  default     = {}
}
