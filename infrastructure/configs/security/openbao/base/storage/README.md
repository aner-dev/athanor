#TODO: 
- to-do list for the s3/rustfs openbao backup 
## rustfs setup: create the bucket
```bash
aws --endpoint-url http://rustfs.storage.svc.cluster.local:9000 s3 mb s3://my-openbao-backups
```
## create the k8s secret 
```bash
kubectl create serviceaccount openbao-backup-sa -n openbao

kubectl create secret generic rustfs-credentials \
  --namespace=openbao \
  --from-literal=access-key="YOUR_RUSTFS_ACCESS_KEY" \
  --from-literal=secret-key="YOUR_RUSTFS_SECRET_KEY"
```
