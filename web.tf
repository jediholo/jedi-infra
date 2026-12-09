// Kubernetes namespace
resource "kubernetes_namespace" "web_ns" {
  metadata {
    name = var.web_namespace
    labels = {
      "name" = var.web_namespace
    }
  }
}

// Network policy for pods in same namespace
resource "kubernetes_network_policy" "web_network_policy_same_ns" {
  metadata {
    name      = "allow-same-namespace"
    namespace = kubernetes_namespace.web_ns.metadata[0].name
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

// Network policy for ingress nginx
resource "kubernetes_network_policy" "web_network_policy_ingress_nginx" {
  metadata {
    name      = "allow-ingress-nginx"
    namespace = kubernetes_namespace.web_ns.metadata[0].name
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

// Network policy for elastic operator
resource "kubernetes_network_policy" "web_network_policy_elastic_system" {
  metadata {
    name      = "allow-elastic-system"
    namespace = kubernetes_namespace.web_ns.metadata[0].name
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

// Network policy for Logstash from JKA Filebeat
resource "kubernetes_network_policy" "web_network_policy_logstash_jka_filebeat" {
  metadata {
    name      = "allow-logstash-from-jka-filebeat"
    namespace = kubernetes_namespace.web_ns.metadata[0].name
  }
  spec {
    policy_types = ["Ingress"]
    pod_selector {
      match_labels = {
        "app.kubernetes.io/name" = "logstash"
      }
    }
    ingress {
      from {
        namespace_selector {
          match_labels = {
            "name" = var.jka_namespace
          }
        }
        pod_selector {
          match_labels = {
            "beat.k8s.elastic.co/name" = "filebeat"
          }
        }
      }
    }
  }
}

// Backups
resource "helm_release" "web_backups" {
  name      = "backups"
  chart     = "${path.module}/web/charts/backups"
  namespace = kubernetes_namespace.web_ns.metadata[0].name

  values = [file("${path.module}/web/values/backups.values.yaml")]

  set_sensitive {
    name  = "secrets.gcs.sa"
    value = base64encode(var.web_backups_sa)
  }
  set_sensitive {
    name  = "secrets.s3.accessKeyId"
    value = var.web_backups_s3_access_key_id
  }
  set_sensitive {
    name  = "secrets.s3.secretAccessKey"
    value = var.web_backups_s3_secret_access_key
  }
  set_sensitive {
    name  = "secrets.swift.openrc"
    value = var.web_backups_openrc
  }
  set_sensitive {
    name  = "secrets.mysql.username"
    value = var.web_backups_mysql_username
  }
  set_sensitive {
    name  = "secrets.mysql.password"
    value = var.web_backups_mysql_password
  }
}

// Default backend
resource "helm_release" "web_default_backend" {
  name      = "default-backend"
  chart     = "${path.module}/web/charts/default-backend"
  namespace = kubernetes_namespace.web_ns.metadata[0].name

  values = [file("${path.module}/web/values/default-backend.values.yaml")]
}

// ActiveMQ broker
resource "helm_release" "web_activemq" {
  name      = "activemq"
  chart     = "${path.module}/web/charts/activemq"
  namespace = kubernetes_namespace.web_ns.metadata[0].name

  values = [file("${path.module}/web/values/activemq.values.yaml")]

  set_sensitive {
    name  = "secrets.admin.password"
    value = var.web_activemq_admin_password
  }
}

// Apache web server
resource "helm_release" "web_apache" {
  name      = "apache"
  chart     = "${path.module}/web/charts/apache"
  namespace = kubernetes_namespace.web_ns.metadata[0].name

  values = [file("${path.module}/web/values/apache.values.yaml")]
}

// Logstash
resource "helm_release" "web_logstash" {
  name      = "logstash"
  chart     = "${path.module}/web/charts/logstash"
  namespace = kubernetes_namespace.web_ns.metadata[0].name

  values = [file("${path.module}/web/values/logstash.values.yaml")]

  set_sensitive {
    name  = "env.ELASTICSEARCH_PASSWORD"
    value = var.web_logstash_elasticsearch_password
  }
  set {
    name  = "env.GOOGLE_PUBSUB_PROJECT_ID"
    value = google_pubsub_topic.web_logstash_pubsub_topic.project
  }
  set {
    name  = "env.GOOGLE_PUBSUB_TOPIC"
    value = google_pubsub_topic.web_logstash_pubsub_topic.name
  }
  set_sensitive {
    name  = "secret.elasticsearch-ca\\.crt"
    value = base64encode(var.web_logstash_elasticsearch_ca)
  }
  set_sensitive {
    name  = "secret.google_pubsub\\.json"
    value = google_service_account_key.web_logstash_sa_key.private_key
  }
}
resource "google_service_account" "web_logstash_sa" {
  project      = var.gcp_project_id
  account_id   = "logstash"
  display_name = "Logstash service account"
}
resource "google_service_account_key" "web_logstash_sa_key" {
  service_account_id = google_service_account.web_logstash_sa.name
}
resource "google_pubsub_topic" "web_logstash_pubsub_topic" {
  project = var.gcp_project_id
  name    = "jka-logs"

  message_storage_policy {
    allowed_persistence_regions = [var.gcp_region]
  }
}
resource "google_pubsub_topic_iam_member" "web_logstash_pubsub_topic_publisher" {
  project = var.gcp_project_id
  topic   = google_pubsub_topic.web_logstash_pubsub_topic.name
  role    = "roles/pubsub.publisher"
  member  = "serviceAccount:${google_service_account.web_logstash_sa.email}"
}

// Mail server (outbound only)
resource "helm_release" "web_mailserver" {
  name      = "mailserver"
  chart     = "${path.module}/web/charts/mailserver"
  namespace = kubernetes_namespace.web_ns.metadata[0].name

  values = [file("${path.module}/web/values/mailserver.values.yaml")]

  set_sensitive {
    name  = "dkim.config.privateKey"
    value = var.web_mailserver_dkim_private_key
  }
}

// Matomo
resource "helm_release" "web_matomo" {
  name      = "matomo"
  chart     = "${path.module}/web/charts/matomo"
  namespace = kubernetes_namespace.web_ns.metadata[0].name

  values = [file("${path.module}/web/values/matomo.values.yaml")]

  set_sensitive {
    name  = "config.matomo.database.username"
    value = var.web_matomo_db_username
  }
  set_sensitive {
    name  = "config.matomo.database.password"
    value = var.web_matomo_db_password
  }
  set_sensitive {
    name  = "config.matomo.General.salt"
    value = var.web_matomo_salt
  }
}

// MySQL database
resource "helm_release" "web_mysql" {
  name      = "mysql"
  chart     = "${path.module}/web/charts/mysql"
  namespace = kubernetes_namespace.web_ns.metadata[0].name

  values = [file("${path.module}/web/values/mysql.values.yaml")]

  set_sensitive {
    name  = "env.MYSQL_ROOT_PASSWORD"
    value = var.web_mysql_root_password
  }
}
resource "helm_release" "web_mysql_slave" {
  name      = "mysql-slave"
  chart     = "${path.module}/web/charts/mysql"
  namespace = kubernetes_namespace.web_ns.metadata[0].name

  values = [file("${path.module}/web/values/mysql-slave.values.yaml")]
}

// phpBB
resource "helm_release" "web_phpbb" {
  name      = "phpbb"
  chart     = "${path.module}/web/charts/phpbb"
  namespace = kubernetes_namespace.web_ns.metadata[0].name

  values = [file("${path.module}/web/values/phpbb.values.yaml")]

  set_sensitive {
    name  = "env.PHPBB_DATABASE_USER"
    value = var.web_phpbb_db_username
  }
  set_sensitive {
    name  = "env.PHPBB_DATABASE_PASSWORD"
    value = var.web_phpbb_db_password
  }
  set_sensitive {
    name  = "anubis.env.ED25519_PRIVATE_KEY_HEX"
    value = var.web_phpbb_anubis_private_key
  }
  set_sensitive {
    name  = "anubis.env.MAXMIND_LICENSE_KEY"
    value = var.web_phpbb_anubis_maxmind_license_key
  }
}

// phpMyAdmin
resource "helm_release" "web_phpmyadmin" {
  name      = "phpmyadmin"
  chart     = "${path.module}/web/charts/phpmyadmin"
  namespace = kubernetes_namespace.web_ns.metadata[0].name

  values = [file("${path.module}/web/values/phpmyadmin.values.yaml")]
}

// n8n
resource "helm_release" "web_n8n" {
  name      = "n8n"
  chart     = "${path.module}/web/charts/n8n"
  namespace = kubernetes_namespace.web_ns.metadata[0].name

  values = [file("${path.module}/web/values/n8n.values.yaml")]
}

// Qdrant
resource "helm_release" "web_qdrant" {
  name      = "qdrant"
  chart     = "${path.module}/web/charts/qdrant"
  namespace = kubernetes_namespace.web_ns.metadata[0].name

  values = [file("${path.module}/web/values/qdrant.values.yaml")]

  set_sensitive {
    name  = "env.QDRANT__SERVICE__API_KEY"
    value = var.web_qdrant_api_key
  }
}

// Redis cache server
resource "helm_release" "web_redis" {
  name      = "redis"
  chart     = "${path.module}/web/charts/redis"
  namespace = kubernetes_namespace.web_ns.metadata[0].name

  values = [file("${path.module}/web/values/redis.values.yaml")]
}

// RPMod Web
resource "helm_release" "web_rpmod" {
  name      = "rpmod"
  chart     = "${path.module}/web/charts/rpmod"
  namespace = kubernetes_namespace.web_ns.metadata[0].name

  values = [file("${path.module}/web/values/rpmod.values.yaml")]

  set_sensitive {
    name  = "config.application.production.resources\\.doctrine\\.connections\\.rpmod\\.dsn"
    value = var.web_rpmod_db_url
  }
  set_sensitive {
    name  = "config.application.production.discord\\.pubkey"
    value = var.web_rpmod_discord_pubkey
  }
  set_sensitive {
    name  = "config.application.production.recaptcha\\.pubkey"
    value = var.web_rpmod_recaptcha_pubkey
  }
  set_sensitive {
    name  = "config.application.production.recaptcha\\.privkey"
    value = var.web_rpmod_recaptcha_privkey
  }
  set_sensitive {
    name  = "certificates.gameasset.privateKey"
    value = var.web_rpmod_gameasset_private_key
  }
  set_sensitive {
    name  = "certificates.gameasset.publicKey"
    value = var.web_rpmod_gameasset_public_key
  }
  set_sensitive {
    name  = "certificates.oidc.jwks"
    value = base64encode(var.web_rpmod_oidc_jwks)
  }
  set_sensitive {
    name  = "certificates.oidc.privateKey"
    value = var.web_rpmod_oidc_private_key
  }
  set_sensitive {
    name  = "certificates.oidc.publicKey"
    value = var.web_rpmod_oidc_public_key
  }
  set_sensitive {
    name  = "anubis.env.ED25519_PRIVATE_KEY_HEX"
    value = var.web_rpmod_anubis_private_key
  }
  set_sensitive {
    name  = "anubis.env.MAXMIND_LICENSE_KEY"
    value = var.web_rpmod_anubis_maxmind_license_key
  }
}

// Static assets
resource "helm_release" "web_static" {
  name      = "static"
  chart     = "${path.module}/web/charts/static"
  namespace = kubernetes_namespace.web_ns.metadata[0].name

  values = [file("${path.module}/web/values/static.values.yaml")]
}

// Wordpress
resource "helm_release" "web_wordpress" {
  name      = "wordpress"
  chart     = "${path.module}/web/charts/wordpress"
  namespace = kubernetes_namespace.web_ns.metadata[0].name

  values = [file("${path.module}/web/values/wordpress.values.yaml")]

  set_sensitive {
    name  = "env.WORDPRESS_DB_USER"
    value = var.web_wordpress_db_username
  }
  set_sensitive {
    name  = "env.WORDPRESS_DB_PASSWORD"
    value = var.web_wordpress_db_password
  }
  set_sensitive {
    name  = "env.WORDPRESS_AUTH_KEY"
    value = var.web_wordpress_auth_key
  }
  set_sensitive {
    name  = "env.WORDPRESS_SECURE_AUTH_KEY"
    value = var.web_wordpress_secure_auth_key
  }
  set_sensitive {
    name  = "env.WORDPRESS_LOGGED_IN_KEY"
    value = var.web_wordpress_logged_in_key
  }
  set_sensitive {
    name  = "env.WORDPRESS_NONCE_KEY"
    value = var.web_wordpress_nonce_key
  }
  set_sensitive {
    name  = "env.WORDPRESS_AUTH_SALT"
    value = var.web_wordpress_auth_salt
  }
  set_sensitive {
    name  = "env.WORDPRESS_SECURE_AUTH_SALT"
    value = var.web_wordpress_secure_auth_salt
  }
  set_sensitive {
    name  = "env.WORDPRESS_LOGGED_IN_SALT"
    value = var.web_wordpress_logged_in_salt
  }
  set_sensitive {
    name  = "env.WORDPRESS_NONCE_SALT"
    value = var.web_wordpress_nonce_salt
  }
  set_sensitive {
    name  = "anubis.env.ED25519_PRIVATE_KEY_HEX"
    value = var.web_wordpress_anubis_private_key
  }
  set_sensitive {
    name  = "anubis.env.MAXMIND_LICENSE_KEY"
    value = var.web_wordpress_anubis_maxmind_license_key
  }
}
