# Deploy and clean up

Run all commands from `final-project/` in one terminal session. You need Terraform 1.17.2, AWS CLI, kubectl and Python 3. The run creates paid AWS resources, so read the [cost plan](aws-run-plan.md) first.

The namespace, Secret, database and cleanup steps are based on the scripts used in the [first AWS run](aws-run-result.md). Two things are new and were not run in AWS yet: installing Jenkins before Argo CD (step 6) and the load command (step 8).

The code accepts only a GitOps repository owned by `diagnosel`. To use another owner, change the checks in `platform/variables.tf`, `modules/argo_cd/charts/templates/project.yaml` and `Django/Jenkinsfile`, and the source URL in `modules/jenkins/values.yaml`.

## 1. Create the state backend

```sh
export AWS_PROFILE=devops-course   # your AWS CLI profile
export AWS_REGION=eu-north-1
cp bootstrap/terraform.tfvars.example bootstrap/terraform.tfvars
cp terraform.tfvars.example terraform.tfvars
```

Fill in both files, then create the S3 bucket and the DynamoDB table.

```sh
terraform -chdir=bootstrap init
terraform -chdir=bootstrap apply
terraform -chdir=bootstrap output -raw backend_config > backend.hcl
```

## 2. Create the AWS infrastructure

```sh
terraform init -backend-config=backend.hcl
terraform apply
```

## 3. Connect to EKS

```sh
export KUBECONFIG="$PWD/kubeconfig"
aws eks update-kubeconfig --name final-project-eks --region eu-north-1 \
  --profile "$AWS_PROFILE" --alias final-project --kubeconfig "$KUBECONFIG"
kubectl get nodes
```

## 4. Create namespaces and Secrets

The Jenkins token needs write access to the GitOps repository only.

```sh
for namespace in jenkins monitoring django; do kubectl create namespace "$namespace"; done

printf 'GitOps token: '; read -rs GITOPS_TOKEN; echo
APP_PASSWORD="$(python3 -c 'import secrets; print(secrets.token_hex(24))')"

kubectl -n jenkins create secret generic jenkins-gitops-writer --from-env-file=/dev/stdin <<EOF
username=diagnosel
token=$GITOPS_TOKEN
EOF

kubectl -n monitoring create secret generic grafana-admin --from-env-file=/dev/stdin <<EOF
admin-user=admin
admin-password=$(python3 -c 'import secrets; print(secrets.token_hex(24))')
EOF

kubectl -n django create secret generic django-app-secrets --from-env-file=/dev/stdin <<EOF
POSTGRES_USER=django_app
POSTGRES_PASSWORD=$APP_PASSWORD
DJANGO_SECRET_KEY=$(python3 -c 'import secrets; print(secrets.token_hex(32))')
EOF
unset GITOPS_TOKEN
```

## 5. Create the Django database user

RDS accepts connections only from EKS, so a temporary pod runs `psql`. PostgreSQL 16 does not let a new user create tables in `public`. Without the `GRANT` on the schema, Django migrations fail.

```sh
terraform output -json django_helm_values |
  python3 -c 'import json, sys; print(json.dumps({"django_helm_values": json.load(sys.stdin)}))' \
  > platform/database.auto.tfvars.json

DB_HOST="$(python3 -c 'import json; print(json.load(open("platform/database.auto.tfvars.json"))["django_helm_values"]["config"]["POSTGRES_HOST"])')"

{
  aws secretsmanager get-secret-value --secret-id "$(terraform output -raw db_master_user_secret_arn)" \
    --query SecretString --output text |
    python3 -c 'import json, sys; s = json.load(sys.stdin); print("PGUSER=" + s["username"]); print("PGPASSWORD=" + s["password"])'
  echo "PGHOST=$DB_HOST"
  echo "PGDATABASE=course_db"
  echo "PGSSLMODE=require"
  echo "DJANGO_DB_PASSWORD=$APP_PASSWORD"
} | kubectl -n django create secret generic db-bootstrap-session --from-env-file=/dev/stdin

kubectl create -f - <<'EOF'
apiVersion: v1
kind: Pod
metadata:
  name: db-bootstrap
  namespace: django
spec:
  restartPolicy: Never
  automountServiceAccountToken: false
  containers:
    - name: psql
      image: postgres:16-alpine
      command: ["sleep", "900"]
      envFrom:
        - secretRef:
            name: db-bootstrap-session
EOF
kubectl -n django wait pod/db-bootstrap --for=condition=Ready --timeout=5m

kubectl -n django exec -i db-bootstrap -- psql -X -v ON_ERROR_STOP=1 <<'SQL'
\getenv app_password DJANGO_DB_PASSWORD
CREATE ROLE django_app LOGIN PASSWORD :'app_password';
GRANT CONNECT, TEMPORARY ON DATABASE course_db TO django_app;
GRANT USAGE, CREATE ON SCHEMA public TO django_app;
SQL
```

Remove the pod and the Secret with the master password when the SQL has finished.

```sh
kubectl -n django delete pod db-bootstrap
kubectl -n django delete secret db-bootstrap-session
unset APP_PASSWORD
```

## 6. Install Jenkins and build the first image

Copy the example file and set `ecr_repository_url` to the value from `terraform output -raw ecr_repository_url`.

```sh
cp platform/terraform.tfvars.example platform/terraform.tfvars
terraform -chdir=platform init -backend-config=../backend.hcl
terraform -chdir=platform apply -target=module.jenkins
kubectl -n jenkins port-forward svc/jenkins 8080:8080
```

Why Jenkins goes first: the chart starts with a placeholder image. If Argo CD starts before Jenkins pushes a real image, its first sync waits for an image that does not exist. This happened in the first run.

Open `http://127.0.0.1:8080`, sign in as `admin` and start `course-final-django`. The command from `terraform -chdir=platform output -raw jenkins_initial_password_command` prints the password. The build must finish with `SUCCESS` and add a commit to the GitOps repository.

## 7. Install Argo CD, Prometheus and Grafana

```sh
terraform -chdir=platform apply
kubectl get all -n jenkins
kubectl get all -n argocd
kubectl get all -n monitoring
kubectl -n argocd get application django
```

The application must show `Synced` and `Healthy`. If a sync still waits for an old image, open the application in Argo CD, stop the operation with **Terminate** in the sync status panel and sync again.

## 8. Check the result

1. **Django.** Open the load balancer address. The JSON must show `course_db`.

   ```sh
   DJANGO_HOST="$(kubectl -n django get svc django-django-app -o jsonpath='{.status.loadBalancer.ingress[0].hostname}')"
   curl --fail "http://$DJANGO_HOST/"
   ```

2. **CI/CD.** Change the release number in `Django/app/core/views.py` and `Django/app/core/tests.py`, then push to `final-project`. After the first build, Jenkins checks the branch about every five minutes. Wait for the build, the GitOps commit and the Argo CD sync. Run `curl` again and check the new text.
3. **Autoscaling.** Start the load, watch the HPA and delete the pod when replicas have grown.

   ```sh
   kubectl run load --image=busybox:1.37 --restart=Never -- sh -c \
     "for i in \$(seq 40); do (while true; do wget -q -O /dev/null http://$DJANGO_HOST/; done) & done; wait"
   kubectl -n django get hpa --watch
   kubectl delete pod load --now
   ```

4. **Grafana.** Run `kubectl -n monitoring port-forward svc/grafana 3000:80`, open `http://127.0.0.1:3000` and find the **Django scaling** dashboard. It shows available replicas, HPA replicas and CPU against the HPA target.

Save screenshots of Jenkins, Argo CD, Grafana and `kubectl get hpa` before cleanup.

## 9. Clean up

Keep this order. The load balancer blocks VPC deletion, and Terraform cannot delete an ECR repository that contains images. The state bucket and lock table go last.

```sh
kubectl -n argocd delete application django --wait
kubectl -n django delete svc --all --wait
kubectl delete namespace django --wait
terraform -chdir=platform destroy
kubectl -n jenkins delete pvc --all --wait

aws ecr batch-delete-image --repository-name final-project-django \
  --image-ids "$(aws ecr list-images --repository-name final-project-django --query 'imageIds[*]' --output json)"
terraform destroy
terraform -chdir=bootstrap destroy
```

Then check in the AWS console that EKS, EC2, disks, load balancers, NAT, RDS, ECR, S3 and DynamoDB have nothing left from this run. Revoke the GitOps token. For the next deployment, start again from step 1 because the state backend is gone too.
