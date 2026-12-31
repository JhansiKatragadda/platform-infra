terraform {
  required_version = ">= 1.5.0"

  required_providers {
    kind = {
      source  = "tehcyx/kind"
      version = "~> 0.13.0"
    }
    kubernetes = {
      source  = "hashicorp/kubernetes"
      version = ">= 2.27.0"
    }
    helm = {
      source  = "hashicorp/helm"
      version = ">=2.12.0"
    }
  }
}

provider "kind" {}

resource "kind_cluster" "temp" {
  name           = "kind-cluster1"
  wait_for_ready = true

  kind_config {
    kind        = "Cluster"
    api_version = "kind.x-k8s.io/v1alpha4"

    node {
      role = "control-plane"

      kubeadm_config_patches = [
        <<-PATCH
        kind: InitConfiguration
        nodeRegistration:
          kubeletExtraArgs:
            node-labels: "ingress-ready=true"
        PATCH
      ]

      extra_port_mappings {
        container_port = 80
        host_port      = 80
        protocol       = "TCP"
      }

      extra_port_mappings {
        container_port = 443
        host_port      = 443
        protocol       = "TCP"
      }
    }

    node {
      role = "worker"
    }

    node {
      role = "worker"
    }
  }
}

# 2. Wire Kubernetes & Helm providers to the newly created cluster
provider "kubernetes" {
  host                   = kind_cluster.temp.endpoint
  client_certificate     = kind_cluster.temp.client_certificate
  client_key             = kind_cluster.temp.client_key
  cluster_ca_certificate = kind_cluster.temp.cluster_ca_certificate
}

provider "helm" {
  kubernetes = {
    host                   = kind_cluster.temp.endpoint
    client_certificate     = kind_cluster.temp.client_certificate
    client_key             = kind_cluster.temp.client_key
    cluster_ca_certificate = kind_cluster.temp.cluster_ca_certificate
  }
}

# 3. Install ingress-nginx automatically after the cluster is ready
resource "helm_release" "ingress_nginx" {
  name             = "ingress-nginx"
  chart = "${path.module}/charts/ingress-nginx-4.15.1.tgz"
  namespace        = "ingress-nginx"
  create_namespace = true
  wait             = true
  timeout          = 300

  set = [
    {
      name  = "controller.hostPort.enabled"
      value = "true"
    },
    {
      name  = "controller.service.type"
      value = "NodePort"
    },
    {
      name  = "controller.nodeSelector.ingress-ready"
      value = "true"
      type  = "string"
    },
    {
      name  = "controller.tolerations[0].key"
      value = "node-role.kubernetes.io/control-plane"
    },
    {
      name  = "controller.tolerations[0].operator"
      value = "Equal"
    },
    {
      name  = "controller.tolerations[0].effect"
      value = "NoSchedule"
    },
    {
      name  = "controller.admissionWebhooks.enabled"
      value = "false"
    },
  ]

  depends_on = [kind_cluster.temp]
}
