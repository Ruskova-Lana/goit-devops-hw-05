# Lesson 5 — Terraform: S3 backend, VPC, ECR

Terraform-проєкт, що розгортає базову інфраструктуру в AWS (регіон `us-west-2`):

- **S3 + DynamoDB** — віддалене зберігання стейтів з версіюванням і блокуванням;
- **VPC** — 3 публічні та 3 приватні підмережі, Internet Gateway, NAT Gateway, таблиці маршрутів;
- **ECR** — приватний репозиторій для Docker-образів з автоматичним скануванням.

## Структура проєкту

```
lesson-5/
│
├── main.tf                  # Провайдер AWS і підключення модулів
├── backend.tf               # Версії Terraform/провайдера і бекенд S3 + DynamoDB
├── outputs.tf               # Загальні вихідні дані з усіх модулів
│
├── modules/
│   ├── s3-backend/          # S3-бакет і DynamoDB-таблиця для стейтів
│   │   ├── s3.tf
│   │   ├── dynamodb.tf
│   │   ├── variables.tf
│   │   └── outputs.tf
│   │
│   ├── vpc/                 # Мережева інфраструктура
│   │   ├── vpc.tf
│   │   ├── routes.tf
│   │   ├── variables.tf
│   │   └── outputs.tf
│   │
│   └── ecr/                 # Репозиторій Docker-образів
│       ├── ecr.tf
│       ├── variables.tf
│       └── outputs.tf
│
└── README.md
```

## Передумови

- Terraform `>= 1.5`
- AWS CLI з налаштованими обліковими даними (`aws configure`) і правами на S3, DynamoDB, EC2/VPC, ECR, IAM (read)
- Унікальна назва S3-бакета: назви бакетів глобальні для всього AWS, тож замініть
  `goit-devops-lesson-5-tfstate` на свою назву **в обох місцях** — у `main.tf` і в `backend.tf`.

## Запуск

### Перший запуск (bootstrap бекенду)

Бекенд S3 посилається на бакет і таблицю, які створює цей же проєкт. Тому під час першого
запуску їх ще не існує, і стейт спочатку зберігається локально:

1. Закоментуйте блок `backend "s3" { ... }` у `backend.tf`.
2. Створіть інфраструктуру:

   ```bash
   terraform init
   terraform plan
   terraform apply
   ```

3. Розкоментуйте блок `backend "s3"` і перенесіть локальний стейт у S3:

   ```bash
   terraform init -migrate-state
   ```

   На питання про копіювання стейту дайте відповідь `yes`. Після цього локальний файл
   `terraform.tfstate` можна видалити — стейт зберігається в S3, а блокування виконується через DynamoDB.

### Подальша робота

```bash
terraform init      # ініціалізація провайдерів, модулів і бекенду
terraform plan      # перегляд запланованих змін
terraform apply     # застосування змін
terraform output    # перегляд вихідних даних (URL бакета, ID VPC, URL ECR тощо)
```

### Видалення інфраструктури

```bash
terraform destroy
```

Бакет зі стейтом знищується разом з іншими ресурсами, тому перед `destroy` краще повернути стейт локально,
інакше Terraform видалить бакет, у який саме намагається записати стейт:

1. Закоментуйте блок `backend "s3"` у `backend.tf`.
2. `terraform init -migrate-state` — стейт копіюється назад у локальний файл.
3. `terraform destroy`.

> NAT Gateway і Elastic IP тарифікуються погодинно, тому не залишайте інфраструктуру запущеною без потреби.

## Модулі

### `s3-backend`

Створює сховище для віддалених стейтів Terraform.

| Ресурс | Призначення |
|---|---|
| `aws_s3_bucket` | Бакет для файлів `terraform.tfstate` |
| `aws_s3_bucket_versioning` | Версіювання — зберігає історію змін стейту, дозволяє відкотитися |
| `aws_s3_bucket_server_side_encryption_configuration` | Шифрування об'єктів (AES256) |
| `aws_s3_bucket_public_access_block` | Блокує будь-який публічний доступ |
| `aws_s3_bucket_ownership_controls` | Вимикає ACL (`BucketOwnerEnforced`) |
| `aws_dynamodb_table` | Таблиця з ключем `LockID` для блокування стейту, режим `PAY_PER_REQUEST` |

Змінні: `bucket_name`, `table_name`, `force_destroy`, `tags`.
Виводи: `s3_bucket_name`, `s3_bucket_arn`, `s3_bucket_url`, `dynamodb_table_name`, `dynamodb_table_arn`.

### `vpc`

Створює мережу `10.0.0.0/16` у трьох зонах доступності.

| Ресурс | Призначення |
|---|---|
| `aws_vpc` | VPC з увімкненими DNS support/hostnames |
| `aws_subnet.public` ×3 | Публічні підмережі `10.0.1.0/24`–`10.0.3.0/24`, інстанси отримують публічну IP |
| `aws_subnet.private` ×3 | Приватні підмережі `10.0.4.0/24`–`10.0.6.0/24` |
| `aws_internet_gateway` | Вихід в інтернет для публічних підмереж |
| `aws_eip` + `aws_nat_gateway` | NAT Gateway у першій публічній підмережі — вихідний трафік з приватних підмереж |
| `aws_route_table.public` | Маршрут `0.0.0.0/0 → Internet Gateway`, прив'язана до публічних підмереж |
| `aws_route_table.private` | Маршрут `0.0.0.0/0 → NAT Gateway`, прив'язана до приватних підмереж |

Для економії використовується один NAT Gateway. Для продакшену зазвичай ставлять по одному NAT Gateway у кожній AZ, щоб збій однієї зони не відрізав від інтернету приватні підмережі в інших.

Змінні: `vpc_cidr_block`, `public_subnets`, `private_subnets`, `availability_zones`, `vpc_name`.
Виводи: `vpc_id`, `vpc_cidr_block`, `public_subnet_ids`, `private_subnet_ids`, `internet_gateway_id`, `nat_gateway_id`, `public_route_table_id`, `private_route_table_id`.

### `ecr`

Створює приватний репозиторій Docker-образів.

| Ресурс | Призначення |
|---|---|
| `aws_ecr_repository` | Репозиторій з `scan_on_push` (сканування на вразливості при кожному push) та шифруванням AES256 |
| `aws_ecr_repository_policy` | Політика доступу: push/pull дозволено лише IAM-сутностям поточного AWS-акаунта |
| `aws_ecr_lifecycle_policy` | Зберігає лише останні `max_image_count` образів (за замовчуванням 30) |

Змінні: `ecr_name`, `scan_on_push`, `image_tag_mutability`, `force_delete`, `max_image_count`.
Виводи: `repository_url`, `repository_arn`, `repository_name`.

Приклад push образу в репозиторій:

```bash
REPO_URL=$(terraform output -raw ecr_repository_url)
aws ecr get-login-password --region us-west-2 | docker login --username AWS --password-stdin "${REPO_URL%%/*}"
docker tag my-app:latest "$REPO_URL:latest"
docker push "$REPO_URL:latest"
```
