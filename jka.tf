# Network policy for pods in same namespace
resource "kubernetes_network_policy_v1" "jka_network_policy_same_ns" {
  metadata {
    name      = "allow-same-namespace"
    namespace = var.jka_namespace
  }
  spec {
    policy_types = ["Ingress"]
    pod_selector {
    }
    ingress {
      from {
        pod_selector {
        }
      }
    }
  }
}

# Network policy for agentgateway
resource "kubernetes_network_policy_v1" "jka_network_policy_agentgateway" {
  metadata {
    name      = "allow-agentgateway"
    namespace = var.jka_namespace
  }
  spec {
    policy_types = ["Ingress"]
    pod_selector {
    }
    ingress {
      from {
        namespace_selector {
          match_labels = {
            "name" = "agentgateway-system"
          }
        }
      }
    }
  }
}

# Network policy for ingress nginx
resource "kubernetes_network_policy_v1" "jka_network_policy_ingress_nginx" {
  metadata {
    name      = "allow-ingress-nginx"
    namespace = var.jka_namespace
  }
  spec {
    policy_types = ["Ingress"]
    pod_selector {
    }
    ingress {
      from {
        namespace_selector {
          match_labels = {
            "name" = "ingress-nginx"
          }
        }
      }
    }
  }
}

# Network policy for elastic operator
resource "kubernetes_network_policy_v1" "jka_network_policy_elastic_system" {
  metadata {
    name      = "allow-elastic-system"
    namespace = var.jka_namespace
  }
  spec {
    policy_types = ["Ingress"]
    pod_selector {
    }
    ingress {
      from {
        namespace_selector {
          match_labels = {
            "name" = "elastic-system"
          }
        }
      }
    }
  }
}

# Network policy for JKA servers
resource "kubernetes_network_policy_v1" "jka_network_policy_jka_server" {
  metadata {
    name      = "allow-jka-server"
    namespace = var.jka_namespace
  }
  spec {
    policy_types = ["Ingress"]
    pod_selector {
      match_labels = {
        "app.kubernetes.io/name" = "jka"
      }
    }
    ingress {}
  }
}

# Network policy for domain-jediholo-net
resource "kubernetes_network_policy_v1" "jka_network_policy_domain_jediholo_net" {
  metadata {
    name      = "allow-domain-jediholo-net"
    namespace = var.jka_namespace
  }
  spec {
    policy_types = ["Ingress"]
    pod_selector {
    }
    ingress {
      from {
        namespace_selector {
          match_labels = {
            "name" = "domain-jediholo-net"
          }
        }
      }
    }
  }
}

# Deployments scale role
resource "kubernetes_role_v1" "jka_role_deployments_scale" {
  metadata {
    name      = "role-deployments-scale"
    namespace = var.jka_namespace
  }
  rule {
    api_groups = ["apps"]
    resources  = ["deployments", "deployments/scale"]
    verbs      = ["get", "patch"]
  }
}

# Deployments scale role binding
resource "kubernetes_role_binding_v1" "jka_rolebinding_deployments_scale" {
  metadata {
    name      = "rolebinding-deployments-scale"
    namespace = var.jka_namespace
  }
  role_ref {
    api_group = "rbac.authorization.k8s.io"
    kind      = "Role"
    name      = kubernetes_role_v1.jka_role_deployments_scale.metadata[0].name
  }
  dynamic "subject" {
    for_each = { for sa in var.jka_deployments_scale_sa : sha1("${sa.name}_${sa.namespace}") => sa }
    content {
      kind      = "ServiceAccount"
      name      = subject.value.name
      namespace = subject.value.namespace
    }
  }
}

# JKA servers
resource "helm_release" "jka_server" {
  for_each  = toset(keys(var.jka_server_hostport))
  name      = each.value
  chart     = "${path.module}/jka/charts/jka"
  namespace = var.jka_namespace

  values = [file("${path.module}/jka/values/${each.value}.values.yaml")]

  set = [
    {
      name  = "service.externalIPs[0]"
      value = var.jka_external_ip
    }
  ]
  set_sensitive = [
    {
      name  = "jka.cvars.g_password"
      value = lookup(var.jka_server_password, each.value, lookup(var.jka_server_password, "default", ""))
    },
    {
      name  = "jka.cvars.rconpassword"
      value = lookup(var.jka_rcon_password, each.value, lookup(var.jka_rcon_password, "default", ""))
    },
    {
      name  = "jka.cvars.rp_accounts_AM_servicePassword"
      value = lookup(var.jka_am_password, each.value, lookup(var.jka_am_password, "default", ""))
    },
    {
      name  = "exporter.env.RCON_PASSWORD"
      value = lookup(var.jka_rcon_password, each.value, lookup(var.jka_rcon_password, "default", ""))
    }
  ]
}

# Backups
resource "helm_release" "jka_backups" {
  name      = "backups"
  chart     = "${path.module}/jka/charts/backups"
  namespace = var.jka_namespace

  values = [file("${path.module}/jka/values/backups.values.yaml")]

  set_sensitive = [
    {
      name  = "secrets.swift.openrc"
      value = var.jka_backups_openrc
    },
    {
      name  = "secrets.gcs.sa"
      value = base64encode(var.jka_backups_sa)
    }
  ]
}

# Filebeat
resource "helm_release" "jka_filebeat" {
  name      = "filebeat"
  chart     = "${path.module}/jka/charts/filebeat"
  namespace = var.jka_namespace

  values = [file("${path.module}/jka/values/filebeat.values.yaml")]
}

# SFTPGo
resource "helm_release" "jka_sftpgo" {
  name      = "sftpgo"
  chart     = "${path.module}/jka/charts/sftpgo"
  namespace = var.jka_namespace

  values = [file("${path.module}/jka/values/sftpgo.values.yaml")]

  set_sensitive = [
    {
      name  = "env.SFTPGO_DEFAULT_ADMIN_PASSWORD"
      value = var.jka_sftpgo_admin_password
    }
  ]
  set = concat(
    [
      {
        name  = "service.sftp.externalIPs[0]"
        value = var.jka_external_ip
      }
    ],
    flatten([
      for i, username in keys(var.jka_server_hostport) : [
        {
          name  = "initdata.users[${i}].status"
          value = "1"
        },
        {
          name  = "initdata.users[${i}].username"
          value = username
        },
        {
          name  = "initdata.users[${i}].password"
          value = "\\{SHA512\\}${sha512(lookup(var.jka_ftp_password, username, lookup(var.jka_ftp_password, "default", "")))}"
        },
        {
          name  = "initdata.users[${i}].permissions./[0]"
          value = "*"
        },
        {
          name  = "initdata.users[${i}].groups[0].name"
          value = "jka"
        },
        {
          name  = "initdata.users[${i}].groups[0].type"
          value = "1"
        }
      ]
    ])
  )
}

# Uptime checks
resource "grafana_synthetic_monitoring_check" "jka_uptime_check" {
  for_each          = var.jka_server_hostport
  job               = replace(each.value, "/:.*$/", "")
  target            = "https://rpmod.jediholo.net/ws/ServerService/rest?method=GetInfo&host=${replace(each.value, "/:.*$/", "")}&port=${replace(each.value, "/^.*:/", "")}"
  enabled           = lookup(var.jka_uptime_check_enabled, each.key, true)
  frequency         = var.uptime_frequency
  timeout           = var.uptime_timeout
  alert_sensitivity = "medium"
  probes = [
    data.grafana_synthetic_monitoring_probes.sm_probes.probes.Paris
  ]
  labels = {
    domain = replace(each.value, "/(^[^.]+\\.|:.*$)/", "")
  }
  settings {
    http {
      fail_if_body_not_matches_regexp = [".*<status>success</status>.*"]
    }
  }
}
