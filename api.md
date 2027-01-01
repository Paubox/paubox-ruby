# Paubox Ruby Gem — API Reference

## Email API

### Authentication

All Email API requests use token-based authentication. The API key alone authenticates — no username is required. Configure the key once globally or pass it per client instance.

**Global configuration:**
```ruby
Paubox.configure do |config|
  config.api_key = ENV['PAUBOX_API_KEY']
end
```

**Per-instance:**
```ruby
client = Paubox::Client.new(api_key: ENV['PAUBOX_API_KEY'])
```

_The `api_user` configuration option is deprecated and ignored._

**Authorization header sent on every request:**
```
Authorization: Token token=<api_key>
```

### Base URL

```
https://api.paubox.com/v1/email
```

All Email API paths below are relative to this base.

---

### Send Message

**POST** `/messages`

Sends a HIPAA-compliant email.

**Request body:**
```json
{
  "data": {
    "message": {
      "recipients": ["recipient@example.com"],
      "cc": [],
      "bcc": [],
      "allowNonTLS": false,
      "headers": {
        "from": "sender@yourdomain.com",
        "reply-to": "reply@yourdomain.com",
        "subject": "Hello"
      },
      "content": {
        "text/plain": "Plain text body",
        "text/html": "<h1>HTML body</h1>"
      },
      "attachments": [
        {
          "fileName": "file.pdf",
          "contentType": "application/pdf",
          "content": "<base64-encoded content>"
        }
      ]
    }
  }
}
```

**Optional fields:**
- `forceSecureNotification` (`"true"` / `"false"`) — forces portal delivery
- `allowNonTLS` (`true` / `false`) — allows delivery without TLS

**Response (200):**
```json
{ "message": "Service OK", "sourceTrackingId": "2a3c048485aa4cf6" }
```

---

### Send Templated Message

**POST** `/templated_messages`

Sends a message using a dynamic template.

**Request body:**
```json
{
  "data": {
    "recipients": ["recipient@example.com"],
    "headers": { "from": "sender@yourdomain.com", "subject": "Hello" },
    "template_name": "My Template",
    "template_values": { "first_name": "Jane", "last_name": "Smith" }
  }
}
```

**Response (200):**
```json
{ "sourceTrackingId": "166904b5-dce7-4de1-92e8-3d505c165ff5", "data": "Service OK" }
```

---

### Get Email Disposition

**GET** `/message_receipt?sourceTrackingId=<id>`

Returns delivery and open status for a sent message.

**Response (200):**
```json
{
  "sourceTrackingId": "2a3c048485aa4cf6",
  "data": {
    "message": {
      "id": "...",
      "message_deliveries": [
        {
          "recipient": "recipient@example.com",
          "status": {
            "deliveryStatus": "delivered",
            "deliveryTime": "2024-01-15T12:54:19-07:00",
            "openedStatus": "opened",
            "openedTime": "2024-01-15T12:55:19-07:00"
          }
        }
      ]
    }
  }
}
```

---

### Dynamic Templates

All paths are relative to the Email API base URL.

| Operation      | Method  | Path                          |
|----------------|---------|-------------------------------|
| List templates | GET     | `/dynamic_templates`          |
| Get template   | GET     | `/dynamic_templates/<id>`     |
| Create         | POST    | `/dynamic_templates`          |
| Update         | PATCH   | `/dynamic_templates/<id>`     |
| Delete         | DELETE  | `/dynamic_templates/<id>`     |

**Create / Update request body** (`multipart/form-data`):
- `data[name]` — template name
- `data[body]` — template file

---

### API Status

**GET** `/status`

Returns service health. No authentication required in practice.

**Response (200):**
```json
{ "message": "Service OK" }
```

---

## Forms API

### Authentication

**None required.** Forms API endpoints are public and designed for form embed use cases. No API key or authorization header is sent.

### Base URL

```
https://api.paubox.com/v1/forms
```

---

### Get Form Metadata

**GET** `/public/form_data/<form_id>`

Returns the full form definition for a given UUID. Used to render a form to a respondent.

**Path parameter:**
- `form_id` (UUID, required) — the form to retrieve

**Response (200):**
```json
{
  "id": "550e8400-e29b-41d4-a716-446655440000",
  "title": "Patient Intake Form",
  "description": "Please complete before your appointment.",
  "form_json": {},
  "form_html": "<form>...</form>",
  "form_css": "form { font-family: sans-serif; }",
  "vanity_url": null,
  "version": 1,
  "active": true,
  "customer_id": 123,
  "signable": false,
  "signature_confirmation_label": null,
  "submission_count": 42,
  "type": null,
  "deleted": false,
  "archived": false,
  "created_at": "2024-01-15T10:30:00Z",
  "updated_at": "2024-06-01T08:00:00Z"
}
```

**Errors:**
- `404` — form not found

**Ruby usage:**
```ruby
client = Paubox::FormsClient.new
form   = client.get_form('550e8400-e29b-41d4-a716-446655440000')

form.title            # => "Patient Intake Form"
form.active?          # => true
form.signable?        # => false
form.submission_count # => 42
```

---

### Submit Form Response

**POST** `/api/forms/<form_id>/submissions`

Submits a respondent's answers for a form. On success, the service stores the submission, increments the submission count, emails configured recipients, and returns 201 with no body. Maximum request size is **250 MB**.

**Path parameter:**
- `form_id` (UUID, required) — the form being submitted

**Request body:**
```json
{
  "form_data": {
    "first_name": "Jane",
    "last_name": "Smith",
    "email": "jane@example.com"
  },
  "attachments": [
    {
      "name": "consent.pdf",
      "content": "<base64-encoded file content>"
    }
  ]
}
```

- `form_data` (object, required) — key-value pairs matching the form's field schema
- `attachments` (array, optional) — file attachments; each item requires `name` (filename) and `content` (base64-encoded)

**Response:**
- `201` — submission accepted (no body)
- `400` — missing required `form_data` field
- `404` — form not found
- `422` — the form requires hCaptcha (`"code": "captcha_required"`), or the submission is invalid

**Forms that require hCaptcha:** only a person on the form page can pass that check. For such a form, `submit_form` sends the response with the client's API key instead (`api_key:` or `forms_api_key`). The key needs the `forms` scope and access to the form, and is sent only when the form asks for it. Without such a key nothing is submitted, and the client raises `Paubox::FormsClient::Error` with `status_code` 422.

**Ruby usage:**
```ruby
client = Paubox::FormsClient.new

# Text fields only
client.submit_form('550e8400-e29b-41d4-a716-446655440000',
  form_data: { first_name: 'Jane', last_name: 'Smith', email: 'jane@example.com' })

# With file attachments
client.submit_form('550e8400-e29b-41d4-a716-446655440000',
  form_data: { first_name: 'Jane', signature: '{signature_field}' },
  attachments: [
    { name: 'consent.pdf', content: Base64.strict_encode64(File.binread('consent.pdf')) }
  ])
```

---

## Webhooks API

A webhook endpoint is a URL you own that Paubox notifies when something happens. These endpoints
manage those subscriptions.

### Authentication

An API key scoped for the events you want, sent as a Bearer header:

```
Authorization: Bearer <SCOPED_API_KEY>
```

Not the Email API's `Token token=`. Which events a key may subscribe to follows from its scopes;
the SDK does not inspect them, so an event the key is not scoped for returns 403 and an
unrecognised one 422.

**Available events**

| Event | Fires when |
| --- | --- |
| `forms.submission.created` | A form submission is received |
| `api_mail_log_delivered` | An Email API message is delivered |
| `api_mail_log_opened` | A delivered message is opened |
| `api_mail_log_temporary_failure` | Delivery fails temporarily |
| `api_mail_log_permanent_failure` | Delivery fails permanently |
| `email.inbound.received` | Inbound mail is received |

The four Email API events keep their legacy `api_mail_log_` names, so a receiver written
against the old Email API webhooks keeps working unchanged. Note these are the names on
the wire: `delivered` or `failed` on their own are rejected as unknown.

The SDK does not check these names. The catalog lives in the service, so an event added
later works here without upgrading the SDK.

### Base URL

```
https://api.paubox.com/v1/webhooks
```

Every request carries the `/endpoints` resource. The bare base is unrouted on the public gateway
by design: the rule is scoped to `/endpoints` so the producers' event-ingest route stays private.

---

### List Webhook Endpoints

**GET** `/endpoints`

Returns the endpoints this key can act on. Endpoints carrying an event the key is not scoped for
are filtered out by the service.

**Query parameters:**
- `page` (integer, optional) — 1-based page number
- `items` (integer, optional) — page size

**Response (200):**
```json
{
  "data": [
    {
      "id": "2ec66c21-bf48-48eb-8d28-f80b2d6b77c7",
      "target_url": "https://example.com/paubox-webhook",
      "status": "active",
      "events": ["forms.submission.created"],
      "created_at": "2026-10-09T01:43:41.639968+00:00",
      "updated_at": "2026-10-09T01:43:41.639968+00:00"
    }
  ],
  "page_info": { "count": 1, "items": 50 }
}
```

`page_info.count` is the total number of matching endpoints, not the length of `data`.

**Ruby usage:**
```ruby
client = Paubox::WebhooksClient.new(api_key: ENV['PAUBOX_WEBHOOKS_API_KEY'])

result = client.list_webhook_endpoints
result = client.list_webhook_endpoints(page: 2, items: 25)
```

Returns the full document — `data` plus `page_info` — since a caller paginating needs both.

---

### Create Webhook Endpoint

**POST** `/endpoints`

**Request body:**
- `target_url` (string, required) — an https URL resolving to a publicly routable address
- `events` (array of strings, required, non-empty)

**Response (201):**
```json
{
  "data": {
    "id": "2ec66c21-bf48-48eb-8d28-f80b2d6b77c7",
    "target_url": "https://example.com/paubox-webhook",
    "status": "active",
    "events": ["forms.submission.created"],
    "created_at": "2026-10-09T01:43:41.639968+00:00",
    "updated_at": "2026-10-09T01:43:41.639968+00:00",
    "signing_secret": "whsec_..."
  },
  "message": "Store this signing_secret now — it is not shown again."
}
```

`signing_secret` is returned only here. It is absent from get and list, and cannot be read back:
recovering from a lost secret means replacing the endpoint.

**Errors:**
- `422` — missing or malformed `target_url`, an empty `events`, an unrecognised event, or a
  `target_url` that already has an endpoint
- `403` — an event this key is not scoped for

**Ruby usage:**
```ruby
endpoint = client.create_webhook_endpoint(
  target_url: 'https://example.com/paubox-webhook',
  events: ['forms.submission.created']
)
endpoint['signing_secret']
```

Returns the endpoint itself, unwrapped from the `data` envelope.

---

### Get Webhook Endpoint

**GET** `/endpoints/<id>`

**Path parameter:**
- `id` (UUID, required)

**Response (200):** the endpoint, wrapped in `data`. The signing secret is not included.

**Errors:**
- `404` — no such endpoint, or it belongs to another account

**Ruby usage:**
```ruby
endpoint = client.get_webhook_endpoint('2ec66c21-bf48-48eb-8d28-f80b2d6b77c7')
```

An id that is not UUID-shaped raises `ArgumentError` before any request is sent.

---

### Update Webhook Endpoint

**PATCH** `/endpoints/<id>`

A partial update: only the fields sent are changed.

**Request body (all optional, at least one required):**
- `target_url` (string)
- `status` (string) — `"active"` or `"disabled"`
- `events` (array of strings) — replaces the list rather than adding to it

**Response (200):** the updated endpoint, wrapped in `data`.

**Ruby usage:**
```ruby
client.update_webhook_endpoint(id, status: 'disabled')
client.update_webhook_endpoint(id, target_url: 'https://example.com/new-hook')
```

`disabled` pauses deliveries without losing the subscription; `active` resumes them.

---

### Delete Webhook Endpoint

**DELETE** `/endpoints/<id>`

**Response:**
- `204` — deleted, no body
- `404` — no such endpoint, or it belongs to another account

Deleting stops every event on that endpoint and discards its signing secret.

**Ruby usage:**
```ruby
client.delete_webhook_endpoint(id) # => true
```

---

### Webhook Errors

Every non-2xx response raises `Paubox::WebhooksClient::Error`:

```ruby
begin
  client.get_webhook_endpoint(id)
rescue Paubox::WebhooksClient::Error => e
  e.status_code   # Integer
  e.message       # the service's own message, e.g. "webhook endpoint not found"
  e.url
  e.response_body # raw response
end
```

The error carries only those fields, so an error reporter capturing locals from the raising frame
never sees the `Authorization` header or the API key.

---

## Email API: Marketing

Contacts, segments, topics, events, broadcasts, automations, imports, exports, templates,
suppressions, settings and the audit log are part of the Paubox Email API. They are served from
the same base URL and authenticated with the same Email API key as the endpoints above, through
`Paubox::MarketingClient`.

### Authentication

The Email API key, sent the same way as for every Email API request. A key with the `email_api`
or `marketing` scope works; there is no separate key to configure.

```ruby
Paubox.configure do |config|
  config.api_key = ENV['PAUBOX_API_KEY']
end

client = Paubox::MarketingClient.new
# or
client = Paubox::MarketingClient.new(api_key: ENV['PAUBOX_API_KEY'])
```

```
Authorization: Token token=<api_key>
```

`MarketingClient.new` takes the same `api_key`, `api_host`, `api_protocol` and `api_version`
options as `Paubox::Client`, plus `upload_timeout` (see [Timeouts](#marketing-timeouts)).

### Base URL

```
https://api.paubox.com/v1/email
```

### Conventions

- Request bodies are hashes, sent as snake_case JSON. Timestamps are RFC 3339 strings and ids are UUIDs.
- Every method returns the parsed JSON response as a Hash.
- Creates and updates on contacts, contact properties, segments, topics, events, broadcasts and
  automations return `{"object" => "<type>", "id" => "<id>"}`. Templates, template folders and
  suppressions return the whole object from creates and updates (201 on create), `create_export`
  returns the whole export (202) and `create_contact_import` / `upload_contact_import` return the
  whole import (201). Deletes return `{"object" => "<type>", "id" => "<id>", "deleted" => true}`.
  Status changes (send, cancel, stop) return the new status; starting an import returns the import;
  settings return the whole settings object.
- Lists return `{"object" => "list", "has_more" => true|false, "data" => [...]}`, newest first.
- A contact can be addressed by id or email, an event definition by id or name, a template by id
  or alias, and a suppression by id or email. Identifiers are URL-escaped for you.
- A `nil` or empty identifier, or one that is `.` or `..`, raises `ArgumentError` before any
  request is made. Identifiers are percent-encoded, so a space is sent as `%20` and a `/` cannot
  change the path.
- An identifier that would name a fixed sub-resource instead also raises `ArgumentError`, so
  `get_contact('imports')` cannot return the import list. The reserved names are `imports` for
  contacts, `preview` and `metrics` for segments, `send` for events, `metrics` for broadcasts and
  automations, and `batch` for suppressions (case-insensitive).

### Paging

Every `list_*` method takes a params hash. Pass `limit` (1-100, default 20), and either `after`
(the `id` of the last item you have, for the next page) or `before` (the `id` of the first item,
for the previous page). Other filters go in the same hash; `nil` values are dropped and arrays are
sent comma-separated.

```ruby
page = client.list_contacts(limit: 100)
while page['has_more']
  page = client.list_contacts(limit: 100, after: page['data'].last['id'])
end
```

### Methods

| Method | Request |
| --- | --- |
| **Contacts** | |
| `list_contacts(params = {})` | `GET /contacts` (`segment_id`, `search`, `deleted`, `status`, paging) |
| `create_contact(attrs)` | `POST /contacts` |
| `get_contact(contact)` | `GET /contacts/{contact}` |
| `update_contact(contact, attrs)` | `PATCH /contacts/{contact}` |
| `delete_contact(contact)` | `DELETE /contacts/{contact}` |
| `restore_contact(contact)` | `POST /contacts/{contact}/restore` |
| `list_contact_segments(contact, params = {})` | `GET /contacts/{contact}/segments` |
| `add_contact_to_segment(contact, segment_id)` | `POST /contacts/{contact}/segments/{segment_id}` |
| `remove_contact_from_segment(contact, segment_id)` | `DELETE /contacts/{contact}/segments/{segment_id}` |
| `list_contact_topics(contact, params = {})` | `GET /contacts/{contact}/topics` |
| `update_contact_topics(contact, topics)` | `PATCH /contacts/{contact}/topics` |
| `list_contact_activity(contact, params = {})` | `GET /contacts/{contact}/activity` |
| `get_contact_engagement(contact)` | `GET /contacts/{contact}/engagement` |
| `list_contact_consent_history(contact, params = {})` | `GET /contacts/{contact}/consent-history` |
| **Contact properties** | |
| `list_contact_properties(params = {})` | `GET /contact-properties` |
| `create_contact_property(attrs)` | `POST /contact-properties` |
| `get_contact_property(id)` | `GET /contact-properties/{id}` |
| `update_contact_property(id, attrs)` | `PATCH /contact-properties/{id}` |
| `delete_contact_property(id)` | `DELETE /contact-properties/{id}` |
| **Contact imports** | |
| `list_contact_imports(params = {})` | `GET /contacts/imports` |
| `create_contact_import(attrs)` | `POST /contacts/imports` (JSON: returns a presigned upload URL) |
| `upload_contact_import(file, params = {})` | `POST /contacts/imports` (multipart, up to 200 MB, starts at once) |
| `get_contact_import(id)` | `GET /contacts/imports/{id}` |
| `preview_contact_import(id)` | `GET /contacts/imports/{id}/preview` |
| `start_contact_import(id, attrs)` | `POST /contacts/imports/{id}/start` |
| **Segments** | |
| `list_segments(params = {})` | `GET /segments` |
| `create_segment(attrs)` | `POST /segments` |
| `preview_segment(attrs)` | `POST /segments/preview` |
| `get_segment_metrics(params = {})` | `GET /segments/metrics` |
| `get_segment(id)` | `GET /segments/{id}` |
| `update_segment(id, attrs)` | `PATCH /segments/{id}` |
| `delete_segment(id)` | `DELETE /segments/{id}` |
| `list_segment_contacts(id, params = {})` | `GET /segments/{id}/contacts` |
| `add_form_to_segment(id, form_id)` | `POST /segments/{id}/forms` |
| `remove_form_from_segment(id, form_id)` | `DELETE /segments/{id}/forms/{form_id}` |
| **Topics** | |
| `list_topics(params = {})` | `GET /topics` |
| `create_topic(attrs)` | `POST /topics` |
| `get_topic(id)` | `GET /topics/{id}` |
| `update_topic(id, attrs)` | `PATCH /topics/{id}` |
| `delete_topic(id)` | `DELETE /topics/{id}` |
| **Events** | |
| `list_events(params = {})` | `GET /events` |
| `create_event(attrs)` | `POST /events` |
| `send_event(attrs)` | `POST /events/send` |
| `get_event(event)` | `GET /events/{id}` |
| `update_event(event, attrs)` | `PATCH /events/{id}` |
| `delete_event(event)` | `DELETE /events/{id}` |
| **Broadcasts** | |
| `list_broadcasts(params = {})` | `GET /broadcasts` |
| `create_broadcast(attrs)` | `POST /broadcasts` (always a draft) |
| `get_broadcast_metrics(params = {})` | `GET /broadcasts/metrics` |
| `get_broadcast(id)` | `GET /broadcasts/{id}` |
| `update_broadcast(id, attrs)` | `PATCH /broadcasts/{id}` |
| `delete_broadcast(id)` | `DELETE /broadcasts/{id}` |
| `duplicate_broadcast(id)` | `POST /broadcasts/{id}/duplicate` |
| `get_broadcast_audience(id)` | `GET /broadcasts/{id}/audience` |
| `preview_broadcast(id, attrs = {})` | `POST /broadcasts/{id}/preview` |
| `test_broadcast(id, attrs)` | `POST /broadcasts/{id}/test` |
| `send_broadcast(id, attrs = {})` | `POST /broadcasts/{id}/send` |
| `cancel_broadcast(id)` | `POST /broadcasts/{id}/cancel` |
| `list_broadcast_recipients(id, type, params = {})` | `GET /broadcasts/{id}/recipients` (`type` is required) |
| `list_broadcast_clicked_links(id, params = {})` | `GET /broadcasts/{id}/clicked-links` |
| **Automations** | |
| `list_automations(params = {})` | `GET /automations` |
| `create_automation(attrs)` | `POST /automations` (always `disabled`) |
| `get_automation_metrics(params = {})` | `GET /automations/metrics` |
| `get_automation(id)` | `GET /automations/{id}` |
| `update_automation(id, attrs)` | `PATCH /automations/{id}` |
| `delete_automation(id)` | `DELETE /automations/{id}` |
| `duplicate_automation(id)` | `POST /automations/{id}/duplicate` |
| `stop_automation(id, attrs = {})` | `POST /automations/{id}/stop` |
| `list_automation_runs(id, params = {})` | `GET /automations/{id}/runs` |
| `get_automation_run(id, run_id)` | `GET /automations/{id}/runs/{run_id}` |
| **Exports** | |
| `list_exports(params = {})` | `GET /exports` |
| `create_export(attrs)` | `POST /exports` |
| `get_export(id)` | `GET /exports/{id}` |
| **Audit log** | |
| `list_audit_log(params = {})` | `GET /audit-log` |
| **Settings** | |
| `get_settings` | `GET /settings` |
| `update_settings(attrs)` | `PATCH /settings` |
| **Templates** | |
| `list_templates(params = {})` | `GET /templates` |
| `create_template(attrs)` | `POST /templates` |
| `get_template(template)` | `GET /templates/{template}` |
| `update_template(template, attrs)` | `PATCH /templates/{template}` |
| `delete_template(template)` | `DELETE /templates/{template}` |
| `publish_template(template)` | `POST /templates/{template}/publish` |
| `duplicate_template(template)` | `POST /templates/{template}/duplicate` |
| `render_template(template, attrs = {})` | `POST /templates/{template}/render` |
| `revert_template(template, version_id)` | `POST /templates/{template}/revert` |
| `list_template_versions(template, params = {})` | `GET /templates/{template}/versions` |
| `get_template_version(template, version_id)` | `GET /templates/{template}/versions/{version_id}` |
| `list_template_folders(params = {})` | `GET /template-folders` |
| `create_template_folder(attrs)` | `POST /template-folders` |
| `get_template_folder(id)` | `GET /template-folders/{id}` |
| `update_template_folder(id, attrs)` | `PATCH /template-folders/{id}` |
| `delete_template_folder(id)` | `DELETE /template-folders/{id}` |
| **Suppressions** | |
| `list_suppressions(params = {})` | `GET /suppressions` |
| `create_suppression(attrs)` | `POST /suppressions` |
| `get_suppression(suppression)` | `GET /suppressions/{suppression}` |
| `delete_suppression(suppression)` | `DELETE /suppressions/{suppression}` |
| `add_suppressions(emails:)` | `POST /suppressions/batch/add` |
| `remove_suppressions(emails: nil, ids: nil)` | `POST /suppressions/batch/remove` (exactly one of the two) |

`/templates` is the Email API's versioned template resource. The older `/dynamic_templates`
endpoints remain available through `Paubox::DynamicTemplates`. Brands are not available at the
public base URL yet, so they have no methods. The unsubscribe page logo upload
(`PUT`/`DELETE /settings/unsubscribe_page/logo`) is reachable at the public base URL, but the SDK
doesn't wrap it yet.

### Examples

```ruby
client.create_contact_property(key: 'plan', type: 'string', fallback_value: 'free')
contact = client.create_contact(email: 'jane@example.com', first_name: 'Jane')
client.update_contact('jane@example.com', properties: { plan: 'pro' })

topic = client.create_topic(name: 'Product news', default_subscription: 'opt_in')
client.update_contact_topics('jane@example.com', [{ id: topic['id'], subscription: 'opt_out' }])

segment = client.create_segment(
  name: 'Pro plan',
  filter: { type: 'rule', field: 'contact.properties.plan', operator: 'eq', value: 'pro' }
)
client.add_form_to_segment(segment['id'], form_id)

client.create_event(name: 'plan_upgraded', schema: { plan: 'string' })
client.send_event(event: 'plan_upgraded', email: 'jane@example.com', payload: { plan: 'pro' })

broadcast = client.create_broadcast(
  segment_id: segment['id'], from: 'news@example.com', subject: 'What is new',
  html: '<p>Hi {{contact.first_name}}</p><p><a href="{{{unsubscribe_url}}}">Unsubscribe</a></p>'
)
audience = client.get_broadcast_audience(broadcast['id'])
client.send_broadcast(broadcast['id'], scheduled_at: 'in 2 hours',
                                       expected_recipients_count: audience['recipients_count'])
client.cancel_broadcast(broadcast['id'])
client.get_broadcast_metrics(broadcast_id: broadcast['id'])

import = client.upload_contact_import(File.open('contacts.csv'),
                                      column_map: { email: 'Email', first_name: 'First name' },
                                      on_conflict: 'upsert')
client.get_contact_import(import['id'])['status']

export = client.create_export(type: 'contacts', segment_id: segment['id'])
client.get_export(export['id'])['download_url']

client.add_suppressions(emails: ['bounced@example.com'])
client.list_audit_log(action: 'broadcast.scheduled', limit: 50)

client.delete_contact('jane@example.com') # => {"object"=>"contact", "id"=>"...", "deleted"=>true}
```

### Marketing Errors

Every non-2xx response raises `Paubox::MarketingClient::Error`. Marketing resources answer
`{"statusCode", "name", "message"}`; switch on `name`.

`message` never contains server text. It is built only from the HTTP status and `name`, for example
`Paubox Email API error 409 conflict`, or `Paubox Email API error 502` when there is no `name`. The
server's text is on `server_message`, and the raw body on `response_body`. Both may contain PHI: a
duplicate create answers `contact '<email>' already exists`. Keep them out of logs and error reports.

Templates, template folders and suppressions answer an auth failure (a bad key or an inactive
account) in the Email API's older format instead:

```json
{"errors": [{"code": 401, "title": "Invalid Access Token", "details": "Access token is missing or does not match endpoint username"}]}
```

For that format `name` is the first error's `title` in snake_case (`invalid_access_token`), `title`
keeps the original (`Invalid Access Token`), `server_message` is its `details` and `status_code` the
HTTP status. For the other format `title` is `nil`. Any other body (an HTML or empty error page)
gives `name` and `server_message` `nil`.

```ruby
begin
  client.create_contact(email: 'jane@example.com')
rescue Paubox::MarketingClient::Error => e
  e.status_code    # 409
  e.name           # "conflict"
  e.message        # "Paubox Email API error 409 conflict"
  e.server_message # "contact 'jane@example.com' already exists" (may contain PHI)
  e.response_body  # raw response (may contain PHI)
end
```

| Status | `name` |
| --- | --- |
| 401 | `missing_api_key`, or `invalid_access_token` on templates, template folders and suppressions |
| 403 | `invalid_api_key`, `forbidden` |
| 404 | `not_found` |
| 409 | `conflict` |
| 422 | `validation_error` |
| 429 | `rate_limit_exceeded` |
| 500 | `internal_server_error` |
| 503 | `service_unavailable` |

It never carries the `Authorization` header, the API key or the request URL, and its `cause` is
`nil`, so a contact email used as an identifier does not end up in error reports or logs.

<a name="marketing-timeouts"></a>
### Timeouts

Requests time out after 30 seconds. `upload_contact_import` waits `upload_timeout` seconds instead,
300 by default:

```ruby
client = Paubox::MarketingClient.new(upload_timeout: 600)
```

A timeout raises `Paubox::MarketingClient::Error` with `name` `timeout`, `status_code` `nil` and the
message `Paubox Email API request timed out`. A timed-out request may still have reached the
server. Retrying a timed-out upload can create a duplicate import, so check `list_contact_imports`
first.
