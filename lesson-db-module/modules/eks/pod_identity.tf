resource "aws_eks_addon" "pod_identity" {
  cluster_name = aws_eks_cluster.this.name
  addon_name   = "eks-pod-identity-agent"
  depends_on   = [aws_eks_node_group.workers]
}

resource "aws_iam_role" "build_agent" {
  name = "${var.cluster_name}-build-agent"
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "pods.eks.amazonaws.com" }
      Action    = ["sts:AssumeRole", "sts:TagSession"]
      Condition = { StringEquals = {
        "aws:RequestTag/eks-cluster-name"           = var.cluster_name
        "aws:RequestTag/kubernetes-namespace"       = "jenkins"
        "aws:RequestTag/kubernetes-service-account" = "jenkins-agent"
      } }
    }]
  })
}

resource "aws_iam_role_policy" "build_agent" {
  name = "push-course-image"
  role = aws_iam_role.build_agent.id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect   = "Allow"
        Action   = ["ecr:GetAuthorizationToken"]
        Resource = "*"
      },
      {
        Effect = "Allow"
        Action = [
          "ecr:BatchCheckLayerAvailability", "ecr:GetDownloadUrlForLayer",
          "ecr:BatchGetImage", "ecr:InitiateLayerUpload", "ecr:UploadLayerPart",
          "ecr:CompleteLayerUpload", "ecr:PutImage"
        ]
        Resource = var.ecr_repository_arn
      }
    ]
  })
}

resource "aws_eks_pod_identity_association" "build_agent" {
  cluster_name    = aws_eks_cluster.this.name
  namespace       = "jenkins"
  service_account = "jenkins-agent"
  role_arn        = aws_iam_role.build_agent.arn
  depends_on      = [aws_eks_addon.pod_identity, aws_iam_role_policy.build_agent]
}
