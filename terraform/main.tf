terraform {
  required_providers {
    kubernetes = {
      source  = "hashicorp/kubernetes"
      version = "~> 2.30"
    }
  }
}

provider "kubernetes" {
  config_path    = "~/.kube/config"
  config_context = "kind-aprendiendo"
}

variable "replicas" {
  type    = number
  default = 2
}

variable "mensaje" {
  type    = string
  default = "Hola desde Terraform"
}

resource "kubernetes_deployment" "mi_app" {
  metadata {
    name   = "mi-app"
    labels = { app = "mi-app" }
  }

  spec {
    replicas = var.replicas

    selector {
      match_labels = { app = "mi-app" }
    }

    template {
      metadata {
        labels = { app = "mi-app" }
      }

      spec {
        container {
          name  = "mi-app"
          image = "mi-app:1.0"

          port {
            container_port = 5000
          }

          env {
            name  = "MENSAJE"
            value = var.mensaje
          }

          readiness_probe {
            http_get {
              path = "/health"
              port = 5000
            }
            initial_delay_seconds = 3
          }
        }
      }
    }
  }
}

resource "kubernetes_service" "mi_app" {
  metadata {
    name = "mi-app"
  }

  spec {
    selector = { app = "mi-app" }

    port {
      port        = 80
      target_port = 5000
    }
  }
}

output "deployment_name" {
  value = kubernetes_deployment.mi_app.metadata[0].name
}
