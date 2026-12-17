terraform {
  required_version = ">= 1.7, < 2.0"
  required_providers {
    hcloud = {
      source  = "hetznercloud/hcloud"
      version = "~> 1.71.0"
    }
  }
}

provider "hcloud" {}
