# Expire zombie delete markers in every bucket.
#
# The minio Helm chart cannot leave a bucket unversioned. Its bucket helper
# renders `versioning` with `default false` and runs `mc version suspend` for
# false, which turns a never-versioned bucket into a *suspended* one. That cannot
# be undone, so dropping the key from the chart values would change nothing.
# In a suspended bucket every DELETE writes a `null` delete marker, and nothing
# ever removes it.
#
# Measured 2026-12-13: Loki retention had been deleting expired chunks on time
# since April, but each deletion left a marker behind. 1.54M of them sat under
# loki/fake/ and the MinIO PVC was at 98% inodes (6.37M of 6.55M), growing by
# ~130k a week. Running out of inodes would have stopped every write to MinIO:
# Velero, CNPG WAL archiving, Loki.
#
# expired_object_delete_marker removes a marker once it is the only version of
# its key, which is exactly that case; MinIO's scanner applies it in the
# background.
locals {
  ilm_buckets = {
    cnpg_backups    = minio_s3_bucket.cnpg_backups.bucket
    loki            = minio_s3_bucket.loki.bucket
    terraform_state = minio_s3_bucket.terraform_state.bucket
    velero          = minio_s3_bucket.velero.bucket
  }
}

resource "minio_ilm_policy" "expire_delete_markers" {
  for_each = local.ilm_buckets
  bucket   = each.value

  rule {
    id                           = "expire-delete-markers"
    expired_object_delete_marker = true
  }
}
