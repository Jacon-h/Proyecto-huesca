# Informe RA3: una empresa se va a la nube (AWS) — Grupo Huesca

Dec 2, 2026 · @Carmen

## Resumen

Recomendamos llevar la empresa a **AWS, región Europa (España) `eu-south-2`**, con servicios gestionados para el DNS, las bases de datos y los ficheros. El coste estimado es de **155,29 USD al mes y 1863 USD al año** (unos 146 USD al mes si se descuentan los 100 GB de salida a Internet gratuitos). Montarlo todo en máquinas virtuales costaría 226,27 USD al mes; apagando la máquina interna fuera de horario, 173,56 USD.

Este informe recoge el trabajo del grupo Huesca sobre el caso de la empresa de 50 personas. Sigue los cuatro bloques del enunciado y termina con la conclusión común. Todas las fuentes son páginas oficiales consultadas el 2 de diciembre de 2026. Los precios van en dólares porque la calculadora de AWS no permite euros, y no incluyen impuestos.

| Persona | Parte |
| --- | --- |
| Andreas | Bloque 1 completo · Bloque 4: infraestructura como código (4.3 y 4.4) |
| Jaime | Bloque 2 completo |
| Álvaro | Bloque 3 completo · Bloque 4: contenedores (4.1 y 4.2) |
| Los tres | Conclusión |

**Cálculos en la calculadora de AWS** (enlaces públicos, sin iniciar sesión):

| Cálculo | Coste mensual |
| --- | --- |
| [Escenario A1: máquinas virtuales encendidas 24/7](https://calculator.aws/#/estimate?id=fca190ec780ed6ddd01926c1a2c6a1ab0b1397fc) | 226,27 USD |
| [Escenario A2: la máquina interna solo de lunes a viernes, de 8 a 15](https://calculator.aws/#/estimate?id=4bdb948cd7979b161f3bcf17e01c2ac8707b4182) | 173,56 USD |
| [Escenario B: con servicios gestionados](https://calculator.aws/#/estimate?id=7e91ef3980d47363b43493b362d08dddfbf04b66) | 155,29 USD |
| [Bloque 3, vía B: WordPress en contenedores](https://calculator.aws/#/estimate?id=c4d799afed80aab070a122e69b5e1425c303a426) | 85,99 USD |

## Bloque 1. El proveedor y sus servicios

*Autor: Andreas*

### 1.1 Ficha del proveedor

AWS tiene una región en Aragón desde noviembre de 2022: Europa (España), `eu-south-2`, con **tres zonas de disponibilidad** ([anuncio de AWS](https://aws.amazon.com/blogs/aws/now-open-aws-region-in-spain)). Es una región *opt-in*: viene desactivada en las cuentas nuevas y hay que activarla antes de desplegar ([lista de regiones](https://docs.aws.amazon.com/global-infrastructure/latest/regions/aws-regions.html)). AWS ha anunciado una inversión de 15 700 millones de euros en ella ([AWS en España](https://aws.amazon.com/local/spain)).

| Región | Código | Zonas | En funcionamiento desde | Fuente oficial |
| --- | --- | --- | --- | --- |
| Europa (Irlanda) | `eu-west-1` | 3 | 10 de diciembre de 2008 (EC2 en Europa) | [Anuncio de AWS](https://aws.amazon.com/about-aws/whats-new/2008/12/10/amazon-ec2-crosses-the-atlantic) |
| Europa (Fráncfort) | `eu-central-1` | 3 | 23 de octubre de 2014 | [Anuncio de AWS](https://aws.amazon.com/about-aws/whats-new/2014/10/23/announcing-the-aws-eu-frankfurt-region) |
| Europa (Londres) | `eu-west-2` | 3 | 13 de diciembre de 2016 | [Anuncio de AWS](https://aws.amazon.com/about-aws/whats-new/2016/12/announcing-the-aws-europe-london-region) |
| Europa (París) | `eu-west-3` | 3 | 18 de diciembre de 2017 | [Anuncio de AWS](https://aws.amazon.com/about-aws/whats-new/2017/12/announcing-the-aws-eu-paris-region) |
| Europa (Estocolmo) | `eu-north-1` | 3 | 12 de diciembre de 2018 | [Anuncio de AWS](https://aws.amazon.com/about-aws/whats-new/2018/12/announcing-the-aws-europe-stockholm-region) |
| Europa (Milán) | `eu-south-1` | 3 | 27 de abril de 2020 | [Anuncio de AWS](https://aws.amazon.com/about-aws/whats-new/2020/04/announcing-the-new-aws-europe-milan-region) |
| Europa (Zúrich) | `eu-central-2` | 3 | 9 de noviembre de 2022 | [Blog de AWS](https://aws.amazon.com/blogs/aws/a-new-aws-region-opens-in-switzerland/) · [Blog de AWS Alpes](https://aws.amazon.com/blogs/alps/h1-2023-news-about-aws-europe-zurich-region) |
| **Europa (España), Aragón** | `eu-south-2` | 3 | Noviembre de 2022 | [Blog de AWS](https://aws.amazon.com/blogs/aws/now-open-aws-region-in-spain) · [Nota de prensa](https://press.aboutamazon.com/2022/11/aws-launches-infrastructure-region-in-spain) |
| European Sovereign Cloud (Brandeburgo) | `eusc-de-east-1` | Varias | 15 de enero de 2026 | [Blog de AWS](https://aws.amazon.com/blogs/aws/opening-the-aws-european-sovereign-cloud) |

El número de zonas de hoy sale de la [lista de regiones](https://docs.aws.amazon.com/global-infrastructure/latest/regions/aws-regions.html). Hay dos matices. En Irlanda, S3 ya funcionaba en Europa desde 2007 y EC2 llegó en diciembre de 2008, así que la «fecha de apertura» depende de qué servicio se tome. Fráncfort y Londres abrieron con dos zonas y después pasaron a tres ([tercera zona de Londres](https://aws.amazon.com/blogs/aws/now-open-third-aws-availability-zone-in-london)). La European Sovereign Cloud es una nube aparte de las demás regiones. Nuestra empresa no la necesita, porque la región de España ya guarda los datos en la UE. En total, AWS tiene hoy 124 zonas en 39 regiones ([infraestructura global](https://aws.amazon.com/about-aws/global-infrastructure/regions_az/)).

**Cuota de mercado.** AWS sigue primero, pero pierde terreno: ha pasado del 29 % al 26 % en un año.

| Proveedor | T3 2025 | T3 2026 |
| --- | --- | --- |
| Amazon | 29 % | 26 % |
| Microsoft | 20 % | 19 % |
| Google | 13 % | 16 % |

Fuente: Synergy Research Group, datos del [T3 2025](https://srgresearch.com/articles/cloud-market-share-trends-big-three-together-hold-63-while-oracle-and-the-neoclouds-inch-higher) y del [T3 2026](https://www.techinsights.com/node/61958) (publicado el 30/10/2026).

**Lo que da gratis a una cuenta nueva.** Desde el 15 de julio de 2025 la capa gratuita funciona con créditos: 100 USD al registrarse y hasta 100 USD más por completar actividades. El plan gratuito dura **6 meses** o hasta gastar los créditos; después la cuenta se suspende y los datos se guardan 90 días. A la mayoría de los clientes nuevos **no se les pide tarjeta**. Más de 30 servicios tienen además límites gratuitos que no caducan, como Lambda, DynamoDB o CloudWatch. Para estudiantes está **AWS Educate**, gratuito y sin tarjeta, y AWS Academy a través del centro educativo. Fuentes: [capa gratuita](https://aws.amazon.com/free/), [preguntas frecuentes](https://aws.amazon.com/free/free-tier-faqs/), [AWS Educate](https://aws.amazon.com/educate) y [capa gratuita de RDS](https://aws.amazon.com/rds/free/).

### 1.2 Tabla de servicios

En 8 de los 19 servicios, una cuenta nueva no tiene nada gratis propio: solo puede gastar los créditos. Lo gratuito «para siempre» se concentra en servicios sin servidor, no en máquinas virtuales ni en bases de datos.

| Categoría | Servicio | Qué hace | Cómo se cobra | Capa gratuita | Fuente |
| --- | --- | --- | --- | --- | --- |
| Máquinas virtuales | Amazon EC2 | Alquila un servidor virtual | Por segundo encendido. t3.medium en España: 0,0456 USD/h | Créditos | [Precios](https://aws.amazon.com/ec2/pricing/on-demand/) |
| Contenedores sin servidor | ECS con Fargate | Ejecuta contenedores sin gestionar máquinas | Por vCPU-hora (0,046552 USD) y GB-hora (0,005112 USD) | Créditos | [Precios](https://aws.amazon.com/fargate/pricing/) |
| Kubernetes gestionado | Amazon EKS | Plano de control de Kubernetes mantenido por AWS | 0,10 USD por clúster y hora, más los nodos | Créditos | [Precios](https://aws.amazon.com/eks/pricing/) |
| Funciones | AWS Lambda | Ejecuta código cuando llega un evento | Por petición y por GB-segundo | 1 millón de peticiones y 400 000 GB-s al mes | [Precios](https://aws.amazon.com/lambda/pricing/) |
| Plataforma web | Elastic Beanstalk | Despliega código y monta los servidores | Sin coste propio: se pagan los recursos que crea | Créditos | [Precios](https://aws.amazon.com/elasticbeanstalk/pricing/) |
| Objetos | Amazon S3 | Guarda ficheros accesibles por URL | Por GB al mes (0,023 USD) y por petición | Créditos | [Precios](https://aws.amazon.com/s3/pricing/) |
| Bloques | Amazon EBS | Disco de una máquina EC2 | Por GB reservado al mes (gp3: 0,088 USD) | 30 GB, 2 millones de E/S, 1 GB de instantáneas | [Precios](https://aws.amazon.com/ebs/pricing/) |
| Ficheros | Amazon EFS | Carpeta NFS compartida | Por GB guardado al mes (0,33 USD) | Créditos | [Precios](https://aws.amazon.com/efs/pricing/) |
| Relacionales | Amazon RDS y Aurora | PostgreSQL, MySQL o MariaDB gestionados | Por hora de instancia, disco y copias | Créditos; en el plan gratuito, solo db.t3.micro y db.t4g.micro | [Capa gratuita](https://aws.amazon.com/rds/free/) |
| NoSQL | DynamoDB | Base de datos clave-valor sin servidor | Por petición y por GB al mes | 25 GB al mes por región | [Precios](https://aws.amazon.com/dynamodb/pricing/) |
| Red privada | Amazon VPC | Red privada de los recursos | Gratis; se pagan extras como cada IP pública (0,005 USD/h) | Créditos | [Precios](https://aws.amazon.com/vpc/pricing/) |
| Balanceo | Elastic Load Balancing | Reparte peticiones entre réplicas | Por hora (0,0252 USD) más unidades de capacidad | Créditos | [Precios](https://aws.amazon.com/elasticloadbalancing/pricing/) |
| DNS | Route 53 | Aloja zonas DNS | 0,50 USD por zona al mes y 0,40 USD por millón de consultas | Consultas *alias* gratis | [Precios](https://aws.amazon.com/route53/pricing/) |
| CDN | CloudFront | Sirve lo estático cerca del usuario | Por uso o tarifa plana | Plan gratuito: 1 millón de peticiones y 100 GB al mes | [Precios](https://aws.amazon.com/cloudfront/pricing/) |
| Identidades | AWS IAM | Controla quién puede hacer qué | Sin coste | Gratis | [Preguntas frecuentes](https://aws.amazon.com/iam/faqs/) |
| Secretos | Secrets Manager | Guarda y rota contraseñas | 0,40 USD por secreto al mes | Créditos | [Precios](https://aws.amazon.com/secrets-manager/pricing/) |
| Registro de imágenes | Amazon ECR | Guarda imágenes Docker | 0,10 USD por GB al mes | 500 MB privados durante un año; 50 GB públicos siempre | [Precios](https://aws.amazon.com/ecr/pricing/) |
| Monitorización | CloudWatch | Métricas, alarmas y registros | Por métrica, alarma y GB de registros | 10 métricas, 10 alarmas y 5 GB de registros al mes | [Precios](https://aws.amazon.com/cloudwatch/pricing/) |
| Infraestructura como código | CloudFormation | Crea infraestructura desde plantillas | Gratis para recursos de AWS | 1000 operaciones de extensiones al mes | [Precios](https://aws.amazon.com/cloudformation/pricing/) |

Los precios son de la región de España. Al rellenar la tabla aparecieron dos novedades que no están en la teoría: un disco EBS nuevo, **gp3a**, que cobra por los datos guardados y no por el tamaño reservado, y los **planes de tarifa plana de CloudFront**.

### 1.3 Servicios retirados o renombrados desde 2023

AWS ha retirado tres servicios en este periodo y ha dado marcha atrás con un cuarto.

| Servicio | Qué era | Qué pasó | Qué hicieron los clientes | Fuente |
| --- | --- | --- | --- | --- |
| AWS OpsWorks Stacks | Configuración de servidores con Chef | Fin de vida el 26 de mayo de 2024 | Migrar a Systems Manager y desvincular sus máquinas EC2 | [Preguntas frecuentes](https://docs.aws.amazon.com/opsworks/latest/userguide/stacks-eol-faqs.html) |
| Amazon QLDB | Base de datos con historial inmutable y verificable | Fin del soporte el 31 de julio de 2025 | Migrar a Aurora PostgreSQL, que pierde la verificación criptográfica | [Documentación](https://docs.aws.amazon.com/es_es/qldb/latest/developerguide/getting-started-next-steps.html) |
| AWS App Mesh | Malla de servicios para microservicios | Cerrado a clientes nuevos en septiembre de 2024; fin del soporte el 30 de septiembre de 2026 | Migrar a ECS Service Connect o a VPC Lattice | [Aviso](https://docs.aws.amazon.com/app-mesh/latest/userguide/appmesh-integrations.html) |
| AWS CodeCommit | Repositorios Git gestionados | Cerrado a clientes nuevos en julio de 2024; vuelve a estar disponible desde el 24 de noviembre de 2025 | Muchos se fueron a GitHub o GitLab; AWS ayuda a quien quiera volver | [Anuncio](https://aws.amazon.com/blogs/devops/aws-codecommit-returns-to-general-availability) |

El caso de CodeCommit enseña que **un servicio propio del proveedor puede desaparecer o cambiar de rumbo**. Por eso mantenemos Forgejo en una máquina virtual (bloque 2).

## Bloque 2. Cuánto costaría

*Autor: Jaime*

### 2.1 Lo que necesita la empresa

Con los requisitos oficiales y la carga prevista, bastan **dos máquinas: una de 4 GB para lo público y otra de 8 GB para lo interno**, con unos 700 GB de disco.

El caso deja algunos datos abiertos, así que los fijamos nosotros:

- La plantilla trabaja de lunes a viernes de 8:00 a 15:00, es decir, 35 horas a la semana.
- Los ficheros crecen un 20 % al año.
- Cada visita a la web descarga unos 2,5 MB.

| Programa | Qué dice su documentación oficial |
| --- | --- |
| [WordPress](https://wordpress.org/about/requirements/) | PHP 8.3 o superior, MariaDB 10.11 o superior, y HTTPS. No da cifras de CPU ni de RAM |
| [Nextcloud](https://docs.nextcloud.com/server/latest/admin_manual/installation/system_requirements.html) | Mínimo 128 MB por proceso y 512 MB recomendados. Sistema de 64 bits. PostgreSQL de la versión 13 a la 17 |
| [Forgejo](https://forgejo.org/docs/latest/admin/installation/) | No publica requisitos de hardware |

| Servicio | RAM estimada | Disco |
| --- | --- | --- |
| WordPress con MariaDB | 1,5 GB | 20 GB |
| BIND | 0,1 GB | Casi nada |
| Nextcloud con PostgreSQL (6 procesos × 512 MB, más la base de datos) | 4 GB | 600 GB (500 GB más un 20 %) |
| Forgejo | 0,5 GB | 10 GB |
| Aplicación de gestión | 1 GB | 10 GB |
| Sistema operativo, por máquina | 0,5 GB | 30 GB |

Con esto, la máquina pública (WordPress, MariaDB y BIND) necesita unos 2,1 GB, y elegimos una **t3.medium** (2 vCPU y 4 GB). La interna (Nextcloud, Forgejo y la aplicación) necesita unos 6 GB, y elegimos una **t3.large** (2 vCPU y 8 GB). Las copias son instantáneas diarias que se guardan 30 días.

El tráfico de salida lo estimamos en **200 GB al mes**: 75 GB de la web (1000 visitas × 2,5 MB × 30 días), 100 GB de Nextcloud fuera de la oficina, 10 GB de Forgejo y algo de margen.

### 2.2 Equivalencias

Pasamos a servicios gestionados lo que no aporta nada mantener en una máquina propia: el DNS, las bases de datos, los ficheros y las copias. Las aplicaciones siguen en máquinas virtuales porque AWS no las ofrece gestionadas.

| Servicio del caso | En AWS | ¿Gestionado o en VM? | Por qué |
| --- | --- | --- | --- |
| WordPress | EC2 | VM | AWS no tiene WordPress gestionado, y con 1000 visitas al día basta una máquina pequeña |
| MariaDB | RDS for MariaDB | Gestionado | AWS se encarga de los parches y de las copias automáticas |
| BIND | Route 53 | Gestionado | Cuesta 0,50 USD por zona al mes y da redundancia sin mantener servidores DNS |
| Nextcloud | EC2, con los ficheros en S3 | VM y almacenamiento gestionado | Nextcloud [admite S3 como almacenamiento principal](https://docs.nextcloud.com/server/latest/admin_manual/configuration_files/primary_storage.html), pero hay que migrar a una instalación nueva: activarlo en la actual deja inaccesibles los ficheros que ya hay |
| PostgreSQL | RDS for PostgreSQL | Gestionado | Una sola instancia con tres bases de datos |
| Forgejo | EC2 | VM | CodeCommit solo guarda Git (sin incidencias ni *pull requests*) y AWS ya intentó retirarlo |
| Aplicación de gestión | EC2 | VM | Es pequeña y solo la usa la plantilla |
| Copias | Instantáneas de EBS, copias de RDS y versiones de S3 | Gestionado | Se programan y se guardan 30 días sin guiones propios |

### 2.3 Escenario A: todo en máquinas virtuales

Todo en dos máquinas virtuales cuesta **226,27 USD al mes**. Si la máquina interna solo se enciende en horario laboral, baja a 173,56 USD.

| Partida (USD/mes) | A1: encendidas siempre | A2: la interna solo en horario |
| --- | --- | --- |
| Cómputo EC2 | 99,87 | 47,16 |
| Discos EBS (50 GB + 650 GB) | 61,60 | 61,60 |
| Instantáneas | 39,50 | 39,50 |
| Salida a Internet (200 GB) | 18,00 | 18,00 |
| Dos IP públicas | 7,30 | 7,30 |
| **Total** | **226,27** | **173,56** |

Enlaces: [A1](https://calculator.aws/#/estimate?id=fca190ec780ed6ddd01926c1a2c6a1ab0b1397fc) y [A2](https://calculator.aws/#/estimate?id=4bdb948cd7979b161f3bcf17e01c2ac8707b4182). En A2 metimos el disco como un servicio aparte: si la máquina no está encendida el 100 % del tiempo, la calculadora supone que el disco se borra al apagarla, y en la realidad se sigue pagando.

### 2.4 Escenario B: con servicios gestionados

Con servicios gestionados el coste baja a **155,29 USD al mes** ([enlace](https://calculator.aws/#/estimate?id=7e91ef3980d47363b43493b362d08dddfbf04b66)).

| Partida | USD/mes |
| --- | --- |
| EC2: t3.small para WordPress y t3.medium para lo interno | 49,93 |
| Discos EBS e instantáneas | 12,17 |
| RDS: MariaDB db.t4g.micro (16,25) y PostgreSQL db.t4g.small (30,31) | 46,56 |
| S3: 600 GB de ficheros y 180 GB de versiones antiguas | 19,93 |
| Route 53: 2 zonas | 1,40 |
| Salida a Internet (200 GB) | 18,00 |
| Dos IP públicas | 7,30 |
| **Total** | **155,29** |

### 2.5 Comparación

B es el escenario más barato, y lo es **gracias a S3**: guardar los 600 GB de Nextcloud en S3 en vez de en disco baja el almacenamiento de 101 USD a 32 USD al mes. Ese ahorro compensa los 47 USD de las bases de datos gestionadas.

| Escenario | Al mes (USD) | Al año (USD) | Partida que más pesa |
| --- | --- | --- | --- |
| A1 | 226,27 | 2715,24 | Cómputo (44 %) |
| A2 | 173,56 | 2082,72 | Discos e instantáneas (58 %) |
| B | 155,29 | 1863,48 | Cómputo (32 %) y RDS (30 %) |

- **Lo que se paga de más en B:** las bases de datos gestionadas no se pueden apagar fuera de horario de forma sencilla, como sí se apaga la máquina interna en A2.
- **Lo que se gana:** parches y copias automáticas y un DNS redundante. Es justo lo que necesita una empresa que no tiene a nadie dedicado a sistemas.
- **Lo que nos sorprendió:**
  - Apagar la máquina interna solo ahorra un 23 %, porque los discos, las copias y las IP públicas se pagan igual.
  - Las IP públicas se cobran estén o no en uso ([precios de VPC](https://aws.amazon.com/vpc/pricing/)).
  - La calculadora no descuenta los 100 GB de salida gratuitos al mes ([precios de EC2](https://aws.amazon.com/ec2/pricing/on-demand/)), unos 9 USD.
  - Al configurar RDS, la calculadora activa por defecto Database Insights, que suma 18,25 USD al mes por base de datos.

## Bloque 3. Desplegar una aplicación y quién responde de qué

*Autor: Álvaro*

### 3.1 Las tres vías del WordPress

AWS no tiene un WordPress gestionado de verdad (SaaS). La opción más cercana es **Lightsail con la imagen de WordPress**, que se configura con asistentes y tiene un precio fijo. Aun así, es una máquina virtual y hay que mantenerla. Por eso la presentamos como la vía C, pero dejando claro que no es SaaS. Lightsail está disponible en la región de España ([regiones de Lightsail](https://docs.aws.amazon.com/lightsail/latest/userguide/understanding-regions-and-availability-zones-in-amazon-lightsail.html)).

| Vía | Tutorial oficial | Servicios | Qué configura el cliente | Dónde quedan los ficheros subidos | Coste al mes |
| --- | --- | --- | --- | --- | --- |
| A. Máquina virtual | [WordPress en Amazon Linux 2023](https://docs.aws.amazon.com/linux/al2023/ug/hosting-wordpress-aml-2023.html) | EC2, EBS, IP elástica y grupo de seguridad | Todo: red y puertos, servidor web, PHP, base de datos, certificado y copias | Disco EBS | Unos 24,81 USD |
| B. Contenedor y base de datos gestionada | [WordPress en ECS con Fargate y EFS](https://aws.amazon.com/blogs/containers/running-wordpress-amazon-ecs-fargate-ecs) | VPC, ECS, Fargate, RDS, EFS y balanceador | Red, definición de la tarea con las variables de conexión, base de datos, EFS, balanceador y certificado | EFS, compartido por todas las réplicas | [85,99 USD](https://calculator.aws/#/estimate?id=c4d799afed80aab070a122e69b5e1425c303a426) |
| C. Lightsail | [WordPress en Lightsail](https://docs.aws.amazon.com/lightsail/latest/userguide/amazon-lightsail-tutorial-launching-and-configuring-wordpress.html) | Lightsail | Región, plan, dominio y HTTPS con asistentes. Las actualizaciones las sigue haciendo el cliente | Disco SSD de la instancia | [12 USD](https://aws.amazon.com/lightsail/pricing/), con 3 TB de transferencia incluidos |

**Número de pasos de cada tutorial.** Lo más revelador no es el número de pasos, sino lo que cada tutorial deja fuera.

| Vía | Pasos | Lo que el tutorial no hace |
| --- | --- | --- |
| A. Máquina virtual | Unos 31 pasos numerados en 6 procedimientos: 4 de instalación, 7 de base de datos, 2 de `wp-config.php` (uno con 5 subpasos), 4 de enlaces permanentes, 5 de permisos y 4 del instalador. Antes hay que montar el servidor LAMP con otro tutorial | **No configura HTTPS** y recomienda con insistencia una IP elástica para que no cambie la dirección ([tutorial](https://docs.aws.amazon.com/linux/al2023/ug/hosting-wordpress-aml-2023.html)) |
| B. Contenedor y base de datos gestionada | 8 apartados: infraestructura base, definición de la tarea, arranque, acceso al panel, prueba de persistencia, autoescalado, Fargate Spot y limpieza. Se hace con la CLI y CloudFormation | Crea **NAT Gateways**, que no hemos incluido en el cálculo y que encarecen la vía B. Usa la imagen de Bitnami, que guarda los datos en `/bitnami/wordpress` sobre EFS ([tutorial](https://aws.amazon.com/blogs/containers/running-wordpress-amazon-ecs-fargate-ecs), de mayo de 2021) |
| C. Lightsail | 5 pasos: crear la cuenta, crear la instancia, configurarla, sacar la contraseña y entrar al panel | Nada esencial: en el paso 3 un asistente configura el dominio, el DNS, la IP estática y un certificado de Let's Encrypt que se renueva solo. No explica quién actualiza WordPress ([tutorial](https://docs.aws.amazon.com/lightsail/latest/userguide/amazon-lightsail-tutorial-launching-and-configuring-wordpress.html)) |

La vía A tiene seis veces más pasos que la C y aun así deja la web sin HTTPS. Esto refuerza la recomendación de la vía C para una empresa sin nadie dedicado a sistemas.

### 3.2 Valoración

- **Para la empresa del caso: la vía C.** Es la más barata, su precio fijo ya incluye la IP pública y la transferencia, y los asistentes resuelven el dominio y el certificado. Aun así, alguien tiene que aplicar las actualizaciones.
- **Para quien quiera controlarlo todo: la vía A.** Puede llevarse el mismo `compose.yaml` que usa hoy.
- **La vía B cuesta 3,5 veces más que la A.** El balanceador y sus IP públicas ya cuestan más que una máquina entera. Solo compensa con mucho tráfico o si se necesita alta disponibilidad.
- **Para cambiar de proveedor:** la vía A es la más fácil y la C también es sencilla, porque dentro hay un WordPress normal. La B es la más atada a AWS, porque ECS, EFS y el balanceador habría que rehacerlos en otro sitio.

### 3.3 El modelo de responsabilidad compartida de AWS

Según la [página oficial](https://aws.amazon.com/compliance/shared-responsibility-model/), AWS responde de la seguridad **de** la nube, desde el sistema operativo del anfitrión y la virtualización hasta los edificios. El cliente responde de la seguridad **en** la nube. La raya se mueve según el servicio: en EC2 el cliente gestiona el sistema invitado, sus parches y el cortafuegos; en S3 o DynamoDB solo gestiona los datos, el cifrado y los permisos.

La página añade tres ideas que no están en la tabla de la teoría:

- **Controles compartidos:** cada parte aplica los suyos en su propia capa. Pasa con los parches, la configuración y la formación del personal.
- **Controles heredados:** el cliente hereda tal cual los controles físicos y ambientales de AWS.
- **Controles exclusivos del cliente:** por ejemplo, cómo separa y dirige sus datos dentro de sus propios entornos.

### 3.4 Quién responde de qué en cada vía

| Capa | A: EC2 | B: Fargate, RDS y EFS | C: Lightsail |
| --- | --- | --- | --- |
| Datos, cuentas y permisos | Cliente | Cliente | Cliente |
| WordPress y plugins | Cliente | Cliente, que tiene que reconstruir la imagen | Cliente |
| Servidor web y PHP | Cliente | Cliente, porque van dentro del contenedor | Cliente |
| Motor de la base de datos | Cliente | AWS (RDS) | Cliente |
| Sistema operativo y parches | Cliente | AWS | Cliente |
| Red y cortafuegos | Cliente | Compartida | Cliente |
| Copias | Cliente | Compartida | Cliente |
| Hardware y centro de datos | AWS | AWS | AWS |

Fargate arranca siempre las tareas nuevas en una plataforma parcheada y retira las que corren en una versión vulnerable ([documentación de Fargate](https://docs.aws.amazon.com/AmazonECS/latest/developerguide/AWS_Fargate.html)). Pero el PHP y el WordPress que hay dentro del contenedor siguen siendo responsabilidad del cliente.

### 3.5 Incidente real: Capital One (2019)

Un cortafuegos de aplicaciones web mal configurado permitió a una atacante obtener credenciales de un rol de IAM. Con ellas leyó más de 700 *buckets* de S3 y se llevó datos de más de 100 millones de personas. El regulador bancario de EE. UU. (OCC) multó a Capital One con **80 millones de dólares** por no evaluar bien los riesgos antes de migrar a la nube ([nota de la OCC](https://occ.gov/news-issuances/news-releases/2020/nr-occ-2020-101.html)). La atacante fue condenada en 2022 ([Departamento de Justicia de EE. UU.](https://www.justice.gov/usao-wdwa/pr/former-seattle-tech-worker-convicted-wire-fraud-and-computer-intrusions)).

Según nuestra tabla, la responsabilidad era **del cliente**, en dos capas: la red (el cortafuegos) y las cuentas y permisos (un rol con demasiados privilegios). Lo habrían evitado el **mínimo privilegio** en IAM, exigir IMDSv2 en las instancias y vigilar la configuración de forma continua.

## Bloque 4. Orquestación e infraestructura como código

*Autores: Álvaro (4.1 y 4.2) y Andreas (4.3 y 4.4)*

### 4.1 Contenedores en AWS

Para 50 personas, Kubernetes no compensa: **solo el plano de control de EKS cuesta unos 73 USD al mes**, casi la mitad de todo el escenario B. Si algún día se llevan los servicios a contenedores, la opción es ECS con Fargate.

|  | ECS con Fargate | EKS |
| --- | --- | --- |
| Qué gestiona AWS | Los servidores y el clúster, y los parches de la plataforma | El plano de control de Kubernetes |
| Qué gestiona el cliente | La imagen, la definición de la tarea, la red y los permisos | Los nodos, la aplicación de las imágenes de sistema parcheadas, los manifiestos y las versiones de Kubernetes |
| Cómo se cobra | ECS es gratis. Fargate cobra por vCPU-hora y GB-hora | Plano de control más nodos |
| Plano de control | No tiene | 0,10 USD/h, unos 73 USD al mes. Sube a 0,60 USD/h en soporte extendido |
| Escalado | Por objetivo, por pasos, programado o predictivo. **El mínimo puede ser 0** | Réplicas con HPA. Nodos repartidos entre varias zonas |
| Si se cae un nodo | Mantiene el número de tareas pedido y arranca otra | Kubernetes mueve los pods a otros nodos. La reparación automática de nodos es opcional |

Fuentes: [precios de ECS](https://aws.amazon.com/ecs/pricing/), [escalado de ECS](https://docs.aws.amazon.com/AmazonECS/latest/developerguide/service-auto-scaling.html), [precios de EKS](https://aws.amazon.com/eks/pricing/) y [grupos de nodos gestionados](https://docs.aws.amazon.com/eks/latest/userguide/managed-node-groups.html).

### 4.2 Los servicios del caso con un orquestador

Solo se pueden replicar sin cambios los servicios sin estado. Las bases de datos y Forgejo, no.

| Servicio | ¿Se replica bien? | Por qué |
| --- | --- | --- |
| WordPress | Sí, con condiciones | Los ficheros subidos tienen que ir a un almacenamiento compartido (EFS o S3) |
| MariaDB y PostgreSQL | No | Varias réplicas escribiendo en el mismo volumen corrompen los datos. Mejor RDS, fuera del orquestador |
| BIND | Sí | Las zonas son de solo lectura y las consultas no guardan estado |
| Nextcloud | Con condiciones | Necesita los ficheros en S3, las sesiones y los bloqueos en Redis y la misma configuración en todas las réplicas |
| Forgejo | Difícil | Los repositorios están en disco. Funciona bien con una sola réplica |
| Aplicación de gestión | Depende | Si guarda las sesiones en disco, cada réplica tiene las suyas; hay que llevarlas a Redis o a la base de datos |

### 4.3 La infraestructura como código de AWS

AWS tiene su propia herramienta, **CloudFormation**, que es gratuita para los recursos de AWS ([precios](https://aws.amazon.com/cloudformation/pricing/)), y el AWS CDK, que genera plantillas de CloudFormation a partir de código. Para Terraform y OpenTofu existe el proveedor `hashicorp/aws`, que va por la [versión 6.53.0](https://releases.hashicorp.com/terraform-provider-aws/).

El ejemplo oficial es el primero de la documentación del recurso `aws_instance` del proveedor de Terraform: [*Basic example using AMI lookup*](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/instance). La documentación sale del repositorio del proveedor, que tiene [licencia Mozilla Public License 2.0](https://github.com/hashicorp/terraform-provider-aws/blob/main/LICENSE) y permite copiar el fragmento. El original busca la imagen de Ubuntu 22.04 y crea una máquina `aws_instance.example` de tipo t3.micro con la etiqueta `HelloWorld`. Lo hemos adaptado a nuestro caso (región de España, Ubuntu 24.04 y t3.small), y cada cambio va comentado en el código:

```hcl
terraform {
  required_providers {
    aws = { source = "hashicorp/aws", version = "~> 6.0" }
  }
}

provider "aws" {
  region = "eu-south-2"                 # añadido: región de España
}

data "aws_ami" "ubuntu" {
  most_recent = true

  filter {
    name   = "name"
    values = ["ubuntu/images/hvm-ssd-gp3/ubuntu-noble-24.04-amd64-server-*"]  # original: 22.04
  }

  filter {
    name   = "virtualization-type"
    values = ["hvm"]
  }

  owners = ["099720109477"]             # Canonical
}

resource "aws_instance" "web" {         # original: "example"
  ami           = data.aws_ami.ubuntu.id
  instance_type = "t3.small"            # original: t3.micro

  tags = {
    Name = "wordpress-huesca"           # original: HelloWorld
  }
}
```

Son 34 líneas, dentro del límite de 40 que pide el enunciado. Qué crea cada bloque y de qué depende:

1. **`terraform { required_providers }`** dice qué complemento descargar (`hashicorp/aws`) y qué versiones acepta: `~> 6.0` quiere decir cualquier 6.x, pero no la 7. No crea nada; lo usa `terraform init`.
2. **`provider "aws"`** fija dónde trabajar, aquí la región de España. Las credenciales no van en el fichero: se leen del entorno.
3. **`data "aws_ami" "ubuntu"`** no crea nada: consulta. Busca la imagen de Ubuntu 24.04 más reciente con virtualización HVM, y solo entre las publicadas por Canonical (`owners`), para no usar una imagen falsa de otra persona. Se busca en lugar de escribir el identificador porque cada región tiene el suyo.
4. **`resource "aws_instance" "web"`** es lo único que se crea: una máquina EC2. Depende del bloque `data`, porque usa `data.aws_ami.ubuntu.id`, así que Terraform hace primero la consulta. Como no indica red, va a la VPC por defecto. Para servir una web le faltarían un grupo de seguridad con los puertos 80 y 443, una IP elástica y un registro DNS.

### 4.4 Código frente a hacerlo a mano

La diferencia principal es que **Terraform es idempotente** y un guion no.

| Situación | Guion de shell o panel web | Terraform |
| --- | --- | --- |
| Se ejecuta dos veces | Se crea otra máquina: dos máquinas y dos facturas | No cambia nada |
| Alguien cambia algo a mano | Nadie se entera | `terraform plan` detecta la deriva |
| Saber cómo está la infraestructura | Hay que mirarlo en el panel | Está escrito en Git, con su historial |

Con el código, la empresa ganaría poder recuperarse de un desastre, tener entornos repetibles y revisar los cambios mediante *pull requests*. A cambio, tendría que aprender Terraform, guardar el estado en un sitio común, cuidar los secretos y no tocar nada a mano.

## Conclusión

*Autores: los tres*

### ¿Llevaríamos la empresa a AWS?

**Sí, con el escenario B y en la región de España.** Cuesta 155,29 USD al mes y 1863 USD al año, o unos 146 USD al mes descontando los 100 GB de salida gratuitos ([cálculo](https://calculator.aws/#/estimate?id=7e91ef3980d47363b43493b362d08dddfbf04b66)). Los datos se quedan en la UE y cerca de los usuarios.

- **El DNS pasa a Route 53** (1,40 USD al mes). Es el cambio más claro: mantener BIND no aporta nada.
- **Las bases de datos pasan a RDS** (46,56 USD al mes). La empresa no tiene a nadie de sistemas y así se ahorra los parches y las copias de los motores.
- **Los ficheros de Nextcloud pasan a S3** (19,93 USD al mes). Es lo que hace que B salga más barato que las máquinas virtuales.
- **WordPress, Nextcloud, Forgejo y la aplicación van en dos máquinas EC2 pequeñas.** Con este tráfico, los contenedores costarían 3,5 veces más sin aportar nada.

Gestionado no quiere decir sin trabajo. Los parches de las máquinas, las actualizaciones de las aplicaciones y, sobre todo, los permisos de IAM siguen siendo responsabilidad de la empresa, como mostró el caso de Capital One. Si nadie va a encargarse, habría que contratar ese mantenimiento.

### Lo que no cuadra

Hemos encontrado ocho cosas contradictorias, desactualizadas o difíciles de averiguar.

| # | Qué encontramos | Dónde |
| --- | --- | --- |
| 1 | AWS dejó de admitir clientes nuevos en CodeCommit en julio de 2024 y lo volvió a abrir en noviembre de 2025. La respuesta a la pregunta de la teoría cambia según la fecha | [Anuncio de AWS](https://aws.amazon.com/blogs/devops/aws-codecommit-returns-to-general-availability) |
| 2 | La calculadora no descuenta los 100 GB de salida gratuitos al mes | [Precios de EC2](https://aws.amazon.com/ec2/pricing/on-demand/) frente a la calculadora |
| 3 | Si la máquina no está encendida todo el mes, la calculadora supone que el disco se borra, aunque en la realidad se sigue pagando | Nota de la calculadora, sección de EC2 |
| 4 | El tutorial oficial de Terraform pide la versión 5 del proveedor, y la teoría también, cuando ya existe la 6.53 | [Tutorial](https://developer.hashicorp.com/terraform/tutorials/aws-get-started/aws-create) y [versiones publicadas](https://releases.hashicorp.com/terraform-provider-aws/) |
| 5 | Según las preguntas frecuentes, a la mayoría no se le pide tarjeta. Otra página de AWS dice que se puede pedir y hacer un cargo de verificación | [Preguntas frecuentes](https://aws.amazon.com/free/free-tier-faqs/) y [Builder Center](https://builder.aws.com/content/3ItFjpMvhpLUOeIFDKX4zTELuKB/how-to-earn-aws-badges-and-get-free-aws-credits-in-2026) |
| 6 | Forgejo no publica requisitos de hardware, y el enunciado pide los oficiales | [Instalación de Forgejo](https://forgejo.org/docs/latest/admin/installation/) |
| 7 | Al configurar RDS, la calculadora activa por defecto Database Insights, que suma 18,25 USD al mes | Calculadora, sección de RDS |
| 8 | Fargate cuesta un 15 % más en España, y los ejemplos de la página de precios son de EE. UU. | [Precios de Fargate](https://aws.amazon.com/fargate/pricing/) frente a la [calculadora](https://calculator.aws/#/estimate?id=c4d799afed80aab070a122e69b5e1425c303a426) |
