# Food-delivery service infrastructure

This repository deploys preview infrastructure for delivery-service,
restaurant-service, and the agents recommendation backend. It also contains
permanent order-service payment infrastructure.

Temporary service runtime stacks:

- `delivery-service-runtime`
- `restaurant-service-runtime`

Temporary shared platform stack:

- `food-delivery-preview-platform`

## Automatic cleanup order

```text
delivery-service-runtime
→ restaurant-service-runtime
→ food-delivery-preview-platform
```

Deleting `delivery-service-runtime` and `restaurant-service-runtime` removes
any ECS Services and Fargate tasks created by those runtime stacks.

The preview platform creates a Fargate-ready ECS cluster. Fargate tasks do not
appear as EC2 container instances in the ECS cluster. If the GitHub secrets
`DELIVERY_SERVICE_IMAGE_URI` and/or `RESTAURANT_SERVICE_IMAGE_URI` are set to
full ECR image URIs, the platform also creates the matching task definition, ECS
Service, CloudWatch log group, task execution role, task role, and Fargate task.
The same behavior applies to agents when the GitHub Actions variable
`AGENTS_SERVICE_IMAGE_URI` is configured.

Deleting `food-delivery-preview-platform` removes:

- ECS cluster
- internal ALB
- listener and listener rules
- delivery and restaurant target groups
- temporary security groups
- temporary API Gateway routes and private integration
- optional delivery-service ECS Service, task definition, task execution role,
  task role, and log group
- optional restaurant-service ECS Service, task definition, task execution role,
  task role, and log group
- optional agents ECS Service, task definition, task execution role, task role,
  log group, and OpenAI secret read policy
- the one-time EventBridge Scheduler schedule

The cleanup does not remove:

- `food-delivery-network`
- `food-delivery-auth-api`
- `food-delivery-cleanup`
- Cognito User Pool
- API Gateway itself
- VPC Link
- ECR repositories and images
- task-definition stacks and revisions
- databases

## Delivery service image

To run delivery-service as part of the platform deployment, set the GitHub
secret `DELIVERY_SERVICE_IMAGE_URI` to the ECR repository URI:

```text
123456789012.dkr.ecr.us-east-1.amazonaws.com/delivery-service/delivery-service
```

When the secret has no tag, or uses `:latest`, the deployment workflow resolves
the newest image in that ECR repository by push time and passes ECS an immutable
digest reference.

You can also pin an exact tag or digest:

```text
123456789012.dkr.ecr.us-east-1.amazonaws.com/delivery-service/delivery-service:a656d39eaab3d1d797f8c825737c3717e167c2ae
123456789012.dkr.ecr.us-east-1.amazonaws.com/delivery-service/delivery-service@sha256:...
```

Use the repository URI or image URI, not the ECR repository ARN. The repository
ARN identifies the repository for IAM, but ECS task definitions need a pullable
image reference.

The delivery API is exposed through API Gateway at:

```text
/api/v1
```

## Delivery service workflow outputs

The delivery-service repository should read:

- `ClusterName`
- `DeliveryTargetGroupArn`
- `DeliveryTaskSecurityGroupId`
- `SubnetIds`
- `AssignPublicIp` (`ENABLED`, because the exported subnets are public)
- `DefaultCapacityProvider` (`FARGATE`)

Its temporary stack must be named:

```text
delivery-service-runtime
```

This external runtime flow is still supported, but it is optional when
`DELIVERY_SERVICE_IMAGE_URI` is configured in the infrastructure repository.

## Restaurant service image

To run restaurant-service as part of the platform deployment, set the GitHub
secret `RESTAURANT_SERVICE_IMAGE_URI` to the ECR repository URI:

```text
123456789012.dkr.ecr.us-east-1.amazonaws.com/delivery-service/restaurant-service
```

When the secret has no tag, or uses `:latest`, the deployment workflow resolves
the newest image in that ECR repository by push time and passes ECS an immutable
digest reference.

You can also pin an exact tag or digest:

```text
123456789012.dkr.ecr.us-east-1.amazonaws.com/delivery-service/restaurant-service:a656d39eaab3d1d797f8c825737c3717e167c2ae
123456789012.dkr.ecr.us-east-1.amazonaws.com/delivery-service/restaurant-service@sha256:...
```

Use the repository URI or image URI, not the ECR repository ARN. The repository
ARN identifies the repository for IAM, but ECS task definitions need a pullable
image reference.

For restaurant API routes that read the database, also set
`SECRET_ARN` to the ARN of a Secrets Manager secret whose JSON contains:

```json
{
  "RESTAURANT_DB_URL": "postgresql://user:password@host:5432/database"
}
```

The platform passes that ARN to the container as `AWS_DB_SECRET_ARN` and gives
the ECS task role `secretsmanager:GetSecretValue` for that secret.

The platform still exports these values if restaurant-service is deployed by a
separate runtime stack:

- `ClusterName`
- `RestaurantTargetGroupArn`
- `RestaurantTaskSecurityGroupId`
- `SubnetIds`
- `AssignPublicIp` (`ENABLED`, because the exported subnets are public)
- `DefaultCapacityProvider` (`FARGATE`)

## Agents image and OpenAI configuration

The agents repository publishes its Fargate image to ECR. Set the GitHub Actions
variable
`AGENTS_SERVICE_IMAGE_URI` to its repository URI:

```text
995303881297.dkr.ecr.us-east-1.amazonaws.com/agents
```

As with the other services, an untagged URI or `:latest` is resolved to the
newest immutable image digest before deployment.

Create a Secrets Manager JSON secret containing only the API key:

```json
{
  "OPENAI_API_KEY": "..."
}
```

The deployment uses this versioned secret ARN:

```text
arn:aws:secretsmanager:us-east-1:995303881297:secret:food-delivery/agents/openai-api-key-preview-6udvdQ
```

The ARN and ECR URI are identifiers, not credentials. ECS injects only the API
key from Secrets Manager.

The remaining OpenAI configuration is versioned in
`infrastructure/preview-platform.yml` with these defaults:

```text
OPENAI_BASE_URL=https://bedrock-mantle.us-east-1.api.aws/v1
OPENAI_MODEL=openai.gpt-oss-20b
OPENAI_TIMEOUT_SECONDS=30
OPENAI_MAX_RETRIES=0
OPENAI_MAX_COMPLETION_TOKENS=800
OPENAI_REASONING_EFFORT=low
```

Override the corresponding `AgentsOpenAi*` CloudFormation parameters when a
different runtime configuration is needed. The agents task calls
restaurant-service through the internal ALB.

The authenticated recommendation endpoint is exposed through API Gateway at:

```text
POST /api/agents/recommendations
```

The gateway rewrites that public path to the backend's internal
`POST /recommendations` route. The ALB health check uses `GET /health`.
