## ARAW Backend

Domain-driven Spring Boot backend for the African Women Researchers platform. It powers storytelling, public profiles for participants and volunteers, rich media management via MinIO, and publication workflows with email notifications.

### Bounded Contexts
- **Content** – Articles and stories (`/api/articles`) with publication lifecycle, tagging, hero media references, and slug management.
- **Community** – Participant, volunteer, mentor, and donor profiles (`/api/community/profiles`) with feature and activation toggles.
- **Media** – Object storage abstraction (`/api/media`) backed by MinIO for images, documents, and other uploads.
- **Notifications** – Publication email fan-out using Gmail SMTP once articles move to the published state.

### Domain-Driven Design Notes
- **Aggregates**: `AlumniClass` (students, gallery items), `Participant`, `Event`, and `Application` enforce invariants and own ordering/display rules; entities expose intentful methods rather than field mutation.
- **Application services**: Orchestrate use cases and transactions (creation, updates, ordering, feedback submission) while delegating validation to aggregates and collaborating with domain services (`ParticipantDomainService`, `FeedbackDomainService`).
- **Repositories**: Domain-facing interfaces live under `domain.*.repository` with JPA adapters in `infrastructure.*.persistence` to keep persistence concerns isolated.
- **Cross-cutting**: Email and media storage sit behind services (`TemplatedEmailService`, `MediaStorageService`) injected into application services; tests use in-memory infra and stubbed config.

### Prerequisites
- Docker Engine with Docker Compose v2

The Docker image builds the project using Java 21 and runs it as an unprivileged user. You do not need Java or Maven installed on the host.

### Configuration
Override with environment variables or profile-specific `application.yml`.

| Purpose | Property | Default |
| --- | --- | --- |
| Database | `SPRING_DATASOURCE_URL`, `SPRING_DATASOURCE_USERNAME`, `SPRING_DATASOURCE_PASSWORD` | `jdbc:postgresql://localhost:5432/springboot_db`, `postgres`, `postgres` |
| JPA | `SPRING_JPA_HIBERNATE_DDL_AUTO` | `update` |
| MinIO | `MINIO_ENDPOINT`, `MINIO_BUCKET`, `MINIO_ACCESS_KEY`, `MINIO_SECRET_KEY`, `MINIO_REGION`, `MINIO_SECURE` | `http://localhost:9000`, `araw-media`, `minioadmin`, `minioadmin`, `us-east-1`, `false` |
| Media URLs | `MINIO_PRESIGNED_EXPIRY_MINUTES` | `60` |
| Notifications | `PUBLICATION_NOTIFICATION_RECIPIENTS`, `PUBLICATION_SITE_URL`, `PUBLICATION_NOTIFICATION_FROM` | _(none)_, `https://www.ara-w.org`, _(derived from `spring.mail.username`)_ |
| Notifications Email | `APPLICATION_BASE_URL`, `FEEDBACK_BASE_URL` | `https://apply.ara-w.org/events`, _(none)_ |
| Gmail SMTP | `MAIL_USERNAME`, `MAIL_PASSWORD` | _(none; email notifications stay unconfigured until supplied)_ |

Test profile (`src/test/resources/application.yml`) runs in-memory H2, disables publication emails, and points mail to a dummy SMTP host.

### Run the complete stack

Copy `.env.example` to `.env` locally or `.env.deploy` on the server, then set strong values for these required variables:

```dotenv
POSTGRES_PASSWORD=replace-with-a-long-random-password
MINIO_ROOT_PASSWORD=replace-with-another-long-random-password
GOOGLE_CLIENT_ID=your-google-oauth-client-id
GOOGLE_CLIENT_SECRET=your-google-oauth-client-secret
```

Optional settings include `POSTGRES_DB`, `POSTGRES_USER`, `MINIO_ROOT_USER`, `MINIO_BUCKET`, `MAIL_USERNAME`, `MAIL_PASSWORD`, `CORS_ALLOWED_ORIGINS`, and `PUBLICATION_NOTIFICATIONS_ENABLED=true` when SMTP is configured. Keep environment files private; they are excluded from the Docker build context and Git.

Start the API, PostgreSQL, and MinIO together:

```bash
./deploy-backend.sh
```

The containers run detached, restart after crashes and host reboots, and retain PostgreSQL and uploaded media in named Docker volumes. They remain running until stopped with `./stop-backend.sh` or `docker compose stop`. Stopping does not delete data. The API binds to `127.0.0.1:8081` by default for a host reverse proxy; MinIO Console is on `127.0.0.1:9901`.

Port overrides: `HOST_BACKEND_PORT` (8081), `HOST_POSTGRES_PORT` (55432), `HOST_MINIO_API_PORT` (9900), and `HOST_MINIO_CONSOLE_PORT` (9901).

Useful commands:

```bash
docker compose --env-file .env.deploy ps
docker compose --env-file .env.deploy logs -f backend
./restart-backend.sh
./stop-backend.sh
```

### Automatic server deployment

`.github/workflows/deploy.yml` deploys each push to `main` over SSH, then builds and starts the Compose stack on the server. Enable it by setting the GitHub Actions repository variable `BACKEND_DEPLOY_ENABLED` to `true`, then configure these repository secrets:

- `DEPLOY_HOST`, `DEPLOY_USER`, `DEPLOY_SSH_KEY`, and `DEPLOY_KNOWN_HOSTS` (the verified SSH host key entry)
- Optional `DEPLOY_PORT` (defaults to 22) and `DEPLOY_PATH` (defaults to `/opt/araw-backend`)

Install Docker Engine and Compose v2 on the server, create `DEPLOY_PATH/.env.deploy` with the required application secrets above, and point `api.ara-w.org` through the server's HTTPS reverse proxy to `127.0.0.1:8081`. The first workflow run creates the checkout directory. The deployment account must have Docker access and permission to write that directory. A new deployment rebuilds the backend and leaves database and media volumes in place. Use `workflow_dispatch` after enabling the variable to deploy the current `main` revision immediately.

### API Overview

#### Articles (`/api/articles`)
- `POST /` – create draft/review/published articles.
- `PUT /{id}` – update content, tags, hero media association, and status.
- `PATCH /{id}/publish|review|archive` – transition lifecycle states.
- `GET /` – list with optional `status` filter (returns paged payload).
- `GET /{id}` / `GET /slug/{slug}` – fetch article by identifier or slug.

Publishing triggers `ArticlePublishedEvent`, which emits Gmail notifications after successful transactions.

#### Community Profiles (`/api/community/profiles`)
- `POST /` – onboard participants, volunteers, mentors, donors, etc.
- `PUT /{id}` – update bio, affiliations, and toggle featured/active flags.
- `PATCH /{id}/activate|deactivate|feature|unfeature` – quick status adjustments.
- `GET /` – search by `type`, `active`, and/or `featured`.
- `GET /{id}` / `GET /slug/{slug}` – retrieve profile details for rendering on the site.

#### Media (`/api/media`)
- `POST /` (multipart) – upload assets to MinIO with category tagging.
- `GET /{id}` – fetch metadata and a presigned download URL.
- `GET /{id}/url` – generate a presigned link only.
- `GET /?category=` – paginated listing filtered by `MediaCategory`.
- `DELETE /{id}` – remove object from MinIO and catalog.

#### Public Applications
- `POST /api/public/events/{applicationSlug}/applications` – open endpoint that (optionally) creates a participant, submits their application, and emails them using the Gmail templates. The event must be published, open for registration, and have capacity.
- `POST /api/public/events/id/{eventId}/applications` – same flow, but resolves the event directly by its UUID instead of the public slug.

#### Application Reviews (admin)
- `POST /api/admin/applications/{applicationId}/reviews` – record an admin review note for an application, including category-specific scores (e.g., interview, profile).
- `GET /api/admin/applications/{applicationId}/reviews` – list all review notes tied to an application for committee visibility.

### Authentication (OAuth 2.0)
- All write operations (POST/PUT/PATCH/DELETE) require a valid Google OAuth 2.0 ID token sent as `Authorization: Bearer <token>`.
- Tokens are validated against the Google issuer (`https://accounts.google.com`) and the configured client id (`spring.security.oauth2.client.registration.google.client-id`).
- Read-only GET requests remain public; Swagger UI and actuator endpoints are also open for diagnostics.
- Configure your Google OAuth client via `GOOGLE_CLIENT_ID` / `GOOGLE_CLIENT_SECRET` or the matching `application.yml` properties. The default redirect URI uses `{baseUrl}/login/oauth2/code/google`.
- Responses use bearer-token 401/403 semantics suitable for single-page apps; sessions remain stateless.

### Testing
```bash
mvn test
```
Coverage includes service-level specifications for article slug uniqueness, publication events, and community profile search semantics.

### Next Steps
- Harden authN/authZ once administrative roles are finalized.
- Extend content search (full-text) and caching for high-traffic stories.
- Expand notification channels (Slack/WhatsApp) alongside email.
- Layer reminder and survey automations onto the new templated email service.
- Introduce moderation workflows for user-generated submissions.
