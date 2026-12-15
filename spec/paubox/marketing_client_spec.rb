# frozen_string_literal: true

require 'spec_helper'
require 'tempfile'

RSpec.describe Paubox::MarketingClient do
  let(:api_key) { 'email-api-key' }
  let(:client)  { described_class.new(api_key: api_key) }
  let(:base)    { 'https://api.paubox.com/v1/email' }
  let(:id)      { '0193b0c2-6f3e-7c4a-9d2e-5f1a2b3c4d5e' }
  let(:id2)     { '0193b0c2-6f3e-7c4a-9d2e-5f1a2b3c4d5f' }
  let(:created) { { 'object' => 'contact', 'id' => id } }

  def stub_json(method, url, response: { 'object' => 'ok' }, status: 200)
    stub_request(method, url).to_return(
      status: status, body: response.to_json, headers: { 'Content-Type' => 'application/json' }
    )
  end

  describe 'configuration' do
    it 'uses the Email API base URL and token header' do
      stub_json(:get, "#{base}/topics")

      client.list_topics

      expect(
        a_request(:get, "#{base}/topics")
          .with(headers: { 'Authorization' => "Token token=#{api_key}", 'Accept' => 'application/json' })
      ).to have_been_made.once
    end

    it 'falls back to Paubox.configuration.api_key' do
      Paubox.configure { |c| c.api_key = 'from-config' }
      stub_json(:get, "#{base}/topics")

      described_class.new.list_topics

      expect(
        a_request(:get, "#{base}/topics").with(headers: { 'Authorization' => 'Token token=from-config' })
      ).to have_been_made.once
      Paubox.configure { |c| c.api_key = nil }
    end

    it 'honours the same host options as Paubox::Client' do
      stub_json(:get, 'http://localhost:3000/v1/email/topics')

      described_class.new(api_key: api_key, api_host: 'localhost:3000', api_protocol: 'http://').list_topics

      expect(a_request(:get, 'http://localhost:3000/v1/email/topics')).to have_been_made.once
    end

    it 'raises before any request when no key is configured' do
      expect { described_class.new(api_key: nil).list_topics }
        .to raise_error(ArgumentError, /api_key is required/)
    end

    it 'raises before any request when an identifier is empty' do
      expect { client.delete_contact(nil) }.to raise_error(ArgumentError, /contacts identifier/)
      expect { client.get_segment('') }.to raise_error(ArgumentError, /segments identifier/)
    end

    it 'rejects dot segments before any request' do
      expect { client.remove_contact_from_segment(id, '..') }.to raise_error(ArgumentError, /must not be "\.\."/)
      expect { client.remove_form_from_segment(id, '.') }.to raise_error(ArgumentError, /must not be "\."/)
      expect { client.get_contact('..') }.to raise_error(ArgumentError, /contacts identifier/)
      expect(a_request(:any, /api\.paubox\.com/)).not_to have_been_made
    end

    it 'requires type for broadcast recipients' do
      expect { client.list_broadcast_recipients(id, nil) }.to raise_error(ArgumentError, /type is required/)
      expect { client.list_broadcast_recipients(id, '') }.to raise_error(ArgumentError, /type is required/)
    end
  end

  describe 'operations' do
    operations = [
      [:list_contacts, [], :get, 'contacts', nil],
      [:create_contact, [{ email: 'jane@example.com', first_name: 'Jane' }], :post, 'contacts',
       { email: 'jane@example.com', first_name: 'Jane' }],
      [:get_contact, [:id], :get, 'contacts/:id', nil],
      [:update_contact, [:id, { properties: { plan: 'pro' } }], :patch, 'contacts/:id',
       { properties: { plan: 'pro' } }],
      [:delete_contact, [:id], :delete, 'contacts/:id', nil],
      [:restore_contact, [:id], :post, 'contacts/:id/restore', nil],
      [:list_contact_segments, [:id], :get, 'contacts/:id/segments', nil],
      [:add_contact_to_segment, %i[id id2], :post, 'contacts/:id/segments/:id2', nil],
      [:remove_contact_from_segment, %i[id id2], :delete, 'contacts/:id/segments/:id2', nil],
      [:list_contact_topics, [:id], :get, 'contacts/:id/topics', nil],
      [:update_contact_topics, [:id, [{ id: 'topic', subscription: 'opt_out' }]], :patch,
       'contacts/:id/topics', { topics: [{ id: 'topic', subscription: 'opt_out' }] }],
      [:list_contact_activity, [:id], :get, 'contacts/:id/activity', nil],
      [:get_contact_engagement, [:id], :get, 'contacts/:id/engagement', nil],
      [:list_contact_consent_history, [:id], :get, 'contacts/:id/consent-history', nil],

      [:list_contact_properties, [], :get, 'contact-properties', nil],
      [:create_contact_property, [{ key: 'plan', type: 'string' }], :post, 'contact-properties',
       { key: 'plan', type: 'string' }],
      [:get_contact_property, [:id], :get, 'contact-properties/:id', nil],
      [:update_contact_property, [:id, { label: 'Plan' }], :patch, 'contact-properties/:id', { label: 'Plan' }],
      [:delete_contact_property, [:id], :delete, 'contact-properties/:id', nil],

      [:list_contact_imports, [], :get, 'contacts/imports', nil],
      [:create_contact_import, [{ file_name: 'c.csv', content_type: 'text/csv', size_bytes: 10 }], :post,
       'contacts/imports', { file_name: 'c.csv', content_type: 'text/csv', size_bytes: 10 }],
      [:get_contact_import, [:id], :get, 'contacts/imports/:id', nil],
      [:preview_contact_import, [:id], :get, 'contacts/imports/:id/preview', nil],
      [:start_contact_import, [:id, { column_map: { email: 'Email' } }], :post, 'contacts/imports/:id/start',
       { column_map: { email: 'Email' } }],

      [:list_segments, [], :get, 'segments', nil],
      [:create_segment, [{ name: 'Pro' }], :post, 'segments', { name: 'Pro' }],
      [:preview_segment, [{ filter: { type: 'and', rules: [] } }], :post, 'segments/preview',
       { filter: { type: 'and', rules: [] } }],
      [:get_segment_metrics, [], :get, 'segments/metrics', nil],
      [:get_segment, [:id], :get, 'segments/:id', nil],
      [:update_segment, [:id, { name: 'Renamed' }], :patch, 'segments/:id', { name: 'Renamed' }],
      [:delete_segment, [:id], :delete, 'segments/:id', nil],
      [:list_segment_contacts, [:id], :get, 'segments/:id/contacts', nil],
      [:add_form_to_segment, %i[id id2], :post, 'segments/:id/forms', { form_id: :id2 }],
      [:remove_form_from_segment, %i[id id2], :delete, 'segments/:id/forms/:id2', nil],

      [:list_topics, [], :get, 'topics', nil],
      [:create_topic, [{ name: 'News', default_subscription: 'opt_in' }], :post, 'topics',
       { name: 'News', default_subscription: 'opt_in' }],
      [:get_topic, [:id], :get, 'topics/:id', nil],
      [:update_topic, [:id, { visibility: 'private' }], :patch, 'topics/:id', { visibility: 'private' }],
      [:delete_topic, [:id], :delete, 'topics/:id', nil],

      [:list_events, [], :get, 'events', nil],
      [:create_event, [{ name: 'plan_upgraded' }], :post, 'events', { name: 'plan_upgraded' }],
      [:send_event, [{ event: 'plan_upgraded', email: 'jane@example.com' }], :post, 'events/send',
       { event: 'plan_upgraded', email: 'jane@example.com' }],
      [:get_event, [:id], :get, 'events/:id', nil],
      [:update_event, [:id, { schema: nil }], :patch, 'events/:id', { schema: nil }],
      [:delete_event, [:id], :delete, 'events/:id', nil],

      [:list_broadcasts, [], :get, 'broadcasts', nil],
      [:create_broadcast, [{ segment_id: 'seg', from: 'a@example.com', subject: 'Hi' }], :post, 'broadcasts',
       { segment_id: 'seg', from: 'a@example.com', subject: 'Hi' }],
      [:get_broadcast_metrics, [], :get, 'broadcasts/metrics', nil],
      [:get_broadcast, [:id], :get, 'broadcasts/:id', nil],
      [:update_broadcast, [:id, { subject: 'New' }], :patch, 'broadcasts/:id', { subject: 'New' }],
      [:delete_broadcast, [:id], :delete, 'broadcasts/:id', nil],
      [:duplicate_broadcast, [:id], :post, 'broadcasts/:id/duplicate', nil],
      [:get_broadcast_audience, [:id], :get, 'broadcasts/:id/audience', nil],
      [:preview_broadcast, [:id], :post, 'broadcasts/:id/preview', {}],
      [:test_broadcast, [:id, { to: ['qa@example.com'] }], :post, 'broadcasts/:id/test', { to: ['qa@example.com'] }],
      [:send_broadcast, [:id, { expected_recipients_count: 1200 }], :post, 'broadcasts/:id/send',
       { expected_recipients_count: 1200 }],
      [:cancel_broadcast, [:id], :post, 'broadcasts/:id/cancel', nil],
      [:list_broadcast_recipients, [:id, 'opened'], :get, 'broadcasts/:id/recipients?type=opened', nil],
      [:list_broadcast_clicked_links, [:id], :get, 'broadcasts/:id/clicked-links', nil],

      [:list_automations, [], :get, 'automations', nil],
      [:create_automation, [{ name: 'Follow-up' }], :post, 'automations', { name: 'Follow-up' }],
      [:get_automation_metrics, [], :get, 'automations/metrics', nil],
      [:get_automation, [:id], :get, 'automations/:id', nil],
      [:update_automation, [:id, { status: 'enabled' }], :patch, 'automations/:id', { status: 'enabled' }],
      [:delete_automation, [:id], :delete, 'automations/:id', nil],
      [:duplicate_automation, [:id], :post, 'automations/:id/duplicate', nil],
      [:stop_automation, [:id, { cancel_runs: true }], :post, 'automations/:id/stop', { cancel_runs: true }],
      [:list_automation_runs, [:id], :get, 'automations/:id/runs', nil],
      [:get_automation_run, %i[id id2], :get, 'automations/:id/runs/:id2', nil],

      [:list_exports, [], :get, 'exports', nil],
      [:create_export, [{ type: 'contacts' }], :post, 'exports', { type: 'contacts' }],
      [:get_export, [:id], :get, 'exports/:id', nil],

      [:list_audit_log, [], :get, 'audit-log', nil],

      [:get_settings, [], :get, 'settings', nil],
      [:update_settings, [{ business: { company_name: 'Acme' } }], :patch, 'settings',
       { business: { company_name: 'Acme' } }],

      [:list_templates, [], :get, 'templates', nil],
      [:create_template, [{ name: 'Welcome', html: '<p>Hi</p>' }], :post, 'templates',
       { name: 'Welcome', html: '<p>Hi</p>' }],
      [:get_template, [:id], :get, 'templates/:id', nil],
      [:update_template, [:id, { subject: 'Hi' }], :patch, 'templates/:id', { subject: 'Hi' }],
      [:delete_template, [:id], :delete, 'templates/:id', nil],
      [:publish_template, [:id], :post, 'templates/:id/publish', nil],
      [:duplicate_template, [:id], :post, 'templates/:id/duplicate', nil],
      [:render_template, [:id, { variables: { name: 'Jane' } }], :post, 'templates/:id/render',
       { variables: { name: 'Jane' } }],
      [:revert_template, %i[id id2], :post, 'templates/:id/revert', { version_id: :id2 }],
      [:list_template_versions, [:id], :get, 'templates/:id/versions', nil],
      [:get_template_version, %i[id id2], :get, 'templates/:id/versions/:id2', nil],

      [:list_template_folders, [], :get, 'template-folders', nil],
      [:create_template_folder, [{ name: 'Onboarding' }], :post, 'template-folders', { name: 'Onboarding' }],
      [:get_template_folder, [:id], :get, 'template-folders/:id', nil],
      [:update_template_folder, [:id, { name: 'Renamed' }], :patch, 'template-folders/:id', { name: 'Renamed' }],
      [:delete_template_folder, [:id], :delete, 'template-folders/:id', nil],

      [:list_suppressions, [], :get, 'suppressions', nil],
      [:create_suppression, [{ email: 'jane@example.com' }], :post, 'suppressions', { email: 'jane@example.com' }],
      [:get_suppression, [:id], :get, 'suppressions/:id', nil],
      [:delete_suppression, [:id], :delete, 'suppressions/:id', nil],
      [:add_suppressions, [['a@example.com']], :post, 'suppressions/batch/add', { emails: ['a@example.com'] }],
      [:remove_suppressions, [{ ids: [:id] }], :post, 'suppressions/batch/remove', { ids: [:id] }]
    ]

    operations.each do |method_name, args, verb, route, body|
      it "##{method_name} sends #{verb.upcase} /#{route}" do
        ids     = { id: id, id2: id2 }
        resolve = lambda do |value|
          case value
          when Symbol then ids.fetch(value, value)
          when Array then value.map { |v| resolve.call(v) }
          when Hash then value.each_with_object({}) { |(k, v), m| m[k] = resolve.call(v) }
          else value
          end
        end
        url = "#{base}/#{route.gsub(':id2', id2).gsub(':id', id)}"
        stub_json(verb, url)

        call_args = resolve.call(args)
        result = if call_args.last.is_a?(Hash) && method_name == :remove_suppressions
                   client.public_send(method_name, **call_args.last)
                 else
                   client.public_send(method_name, *call_args)
                 end

        expect(result).to eq('object' => 'ok')
        expectation = a_request(verb, url)
        if body.nil?
          expectation = expectation.with { |req| req.body.nil? || req.body.empty? }
        else
          expectation = expectation.with(body: resolve.call(body).to_json,
                                         headers: { 'Content-Type' => 'application/json' })
        end
        expect(expectation).to have_been_made.once
      end
    end

    it 'covers every operation published at /v1/email' do
      expect(operations.size).to eq(97)
    end
  end

  describe 'responses' do
    it 'returns the create envelope' do
      stub_json(:post, "#{base}/contacts", response: created, status: 201)

      expect(client.create_contact(email: 'jane@example.com')).to eq(created)
    end

    it 'returns the full object from creates on templates, suppressions, exports and imports' do
      template = { 'object' => 'template', 'id' => id, 'name' => 'Welcome', 'status' => 'draft' }
      stub_json(:post, "#{base}/templates", response: template, status: 201)
      export = { 'object' => 'export', 'id' => id, 'status' => 'queued' }
      stub_json(:post, "#{base}/exports", response: export, status: 202)

      expect(client.create_template(name: 'Welcome')).to eq(template)
      expect(client.create_export(type: 'contacts')).to eq(export)
    end

    it 'returns the delete envelope' do
      envelope = { 'object' => 'contact', 'id' => id, 'deleted' => true }
      stub_json(:delete, "#{base}/contacts/#{id}", response: envelope)

      result = client.delete_contact(id)

      expect(result['deleted']).to be(true)
      expect(result['id']).to eq(id)
    end

    it 'returns list documents with has_more and data' do
      list = { 'object' => 'list', 'has_more' => true, 'data' => [{ 'object' => 'topic', 'id' => id }] }
      stub_json(:get, "#{base}/topics", response: list)

      result = client.list_topics

      expect(result['has_more']).to be(true)
      expect(result['data'].first['id']).to eq(id)
    end
  end

  describe 'paging and query parameters' do
    it 'sends limit, after and before' do
      url = "#{base}/contacts?limit=100&after=#{id}"
      stub_json(:get, url)

      client.list_contacts(limit: 100, after: id, before: nil)

      expect(a_request(:get, url)).to have_been_made.once
    end

    it 'sends before for the previous page' do
      url = "#{base}/segments/#{id}/contacts?before=#{id2}"
      stub_json(:get, url)

      client.list_segment_contacts(id, before: id2)

      expect(a_request(:get, url)).to have_been_made.once
    end

    it 'joins array filters with commas' do
      url = "#{base}/broadcasts/metrics?metrics=sent%2Copened&broadcast_id=#{id}%2C#{id2}"
      stub_json(:get, url)

      client.get_broadcast_metrics(metrics: %w[sent opened], broadcast_id: [id, id2])

      expect(a_request(:get, url)).to have_been_made.once
    end

    it 'escapes a contact addressed by email' do
      url = "#{base}/contacts/jane%2Btag%40example.com"
      stub_json(:get, url)

      client.get_contact('jane+tag@example.com')

      expect(a_request(:get, url)).to have_been_made.once
    end

    it 'encodes spaces in a path segment as %20' do
      url = "#{base}/events/plan%20upgraded"
      stub_json(:get, url)

      client.get_event('plan upgraded')

      expect(a_request(:get, url)).to have_been_made.once
    end

    it 'keeps a slash in an identifier from changing the path' do
      url = "#{base}/templates/a%2F..%2F..%2Fforms"
      stub_json(:get, url)

      client.get_template('a/../../forms')

      expect(a_request(:get, url)).to have_been_made.once
    end

    it 'sends type and paging for broadcast recipients' do
      url = "#{base}/broadcasts/#{id}/recipients?limit=10&type=clicked"
      stub_json(:get, url)

      client.list_broadcast_recipients(id, 'clicked', limit: 10)

      expect(a_request(:get, url)).to have_been_made.once
    end
  end

  describe '#upload_contact_import' do
    it 'posts the file as multipart with JSON-encoded structured fields' do
      file = Tempfile.new(['contacts', '.csv'])
      file.write("Email\njane@example.com\n")
      file.rewind
      stub_json(:post, "#{base}/contacts/imports", response: { 'object' => 'contact_import', 'id' => id },
                                                   status: 201)

      result = client.upload_contact_import(file, column_map: { email: 'Email' }, on_conflict: 'upsert')

      expect(result['id']).to eq(id)
      expect(
        a_request(:post, "#{base}/contacts/imports").with do |req|
          req.headers['Content-Type'].start_with?('multipart/form-data') &&
            req.body.include?('{"email":"Email"}') &&
            req.body.include?('upsert') &&
            req.body.include?('jane@example.com')
        end
      ).to have_been_made.once
    ensure
      file.close!
    end
  end

  describe '#remove_suppressions' do
    it 'requires exactly one of emails: or ids:' do
      expect { client.remove_suppressions }.to raise_error(ArgumentError, /exactly one/)
      expect { client.remove_suppressions(emails: ['a@example.com'], ids: [id]) }
        .to raise_error(ArgumentError, /exactly one/)
    end
  end

  describe 'errors' do
    it 'maps the error envelope onto Paubox::MarketingClient::Error, keeping name' do
      body = { 'statusCode' => 409, 'name' => 'conflict', 'message' => 'a contact with this email exists' }
      stub_json(:post, "#{base}/contacts", response: body, status: 409)

      expect { client.create_contact(email: 'jane@example.com') }.to raise_error(described_class::Error) { |e|
        expect(e.status_code).to eq(409)
        expect(e.name).to eq('conflict')
        expect(e.message).to eq('a contact with this email exists')
        expect(e.response_body).to eq(body.to_json)
      }
    end

    it 'maps a 422 validation_error' do
      body = { 'statusCode' => 422, 'name' => 'validation_error', 'message' => '`limit`: must be 1-100' }
      stub_json(:get, "#{base}/contacts?limit=500", response: body, status: 422)

      expect { client.list_contacts(limit: 500) }.to raise_error(described_class::Error) { |e|
        expect(e.status_code).to eq(422)
        expect(e.name).to eq('validation_error')
      }
    end

    it 'maps the invalid key answer from a Marketing resource' do
      body = '{"statusCode":403,"name":"invalid_api_key","message":"API key is invalid"}'
      stub_request(:get, "#{base}/contacts").to_return(status: 403, body: body,
                                                       headers: { 'Content-Type' => 'application/json' })

      expect { client.list_contacts }.to raise_error(described_class::Error) { |e|
        expect(e.status_code).to eq(403)
        expect(e.name).to eq('invalid_api_key')
        expect(e.message).to eq('API key is invalid')
      }
    end

    it 'maps the errors-array answer from templates, template folders and suppressions' do
      body = '{"errors":[{"code":401,"details":"Access token is missing or does not match endpoint username",' \
             '"title":"Invalid Access Token"}]}'
      %w[templates template-folders suppressions].each do |resource|
        stub_request(:get, "#{base}/#{resource}").to_return(status: 401, body: body,
                                                            headers: { 'Content-Type' => 'application/json' })
      end

      %i[list_templates list_template_folders list_suppressions].each do |method_name|
        expect { client.public_send(method_name) }.to raise_error(described_class::Error) { |e|
          expect(e.status_code).to eq(401)
          expect(e.name).to eq('Invalid Access Token')
          expect(e.message).to eq('Access token is missing or does not match endpoint username')
          expect(e.response_body).to eq(body)
        }
      end
    end

    it 'falls back to a generic message when the body is not the envelope' do
      stub_request(:get, "#{base}/topics").to_return(status: 502, body: '<html>bad gateway</html>')

      expect { client.list_topics }.to raise_error(described_class::Error) { |e|
        expect(e.status_code).to eq(502)
        expect(e.name).to be_nil
        expect(e.message).to eq('Paubox Email API request failed (status 502)')
      }
    end

    it 'falls back to a generic message for an empty 404' do
      stub_request(:get, "#{base}/topics").to_return(status: 404, body: '')

      expect { client.list_topics }.to raise_error(described_class::Error) { |e|
        expect(e.status_code).to eq(404)
        expect(e.name).to be_nil
        expect(e.message).to eq('Paubox Email API request failed (status 404)')
      }
    end

    it 'never exposes a contact email used as an identifier on the error' do
      email = 'jane.doe+vip@example.com'
      stub_request(:delete, "#{base}/contacts/jane.doe%2Bvip%40example.com")
        .to_return(status: 404, body: { 'statusCode' => 404, 'name' => 'not_found', 'message' => 'contact not found' }.to_json)
      stub_request(:get, "#{base}/contacts/jane.doe%2Bvip%40example.com/segments?limit=5")
        .to_return(status: 502, body: '')

      [-> { client.delete_contact(email) }, -> { client.list_contact_segments(email, limit: 5) }].each do |call|
        expect { call.call }.to raise_error(described_class::Error) { |e|
          expect(e).not_to respond_to(:url)
          dump = [e.message, e.inspect, e.full_message,
                  *e.instance_variables.map { |v| e.instance_variable_get(v).to_s }].join("\n")
          expect(dump).not_to include(email)
          expect(dump).not_to include('jane.doe%2Bvip%40example.com')
          expect(dump).not_to include('jane.doe')
        }
      end
    end

    it 'never exposes the api key on the error' do
      stub_json(:get, "#{base}/topics", response: { 'name' => 'invalid_api_key', 'message' => 'no' }, status: 403)

      expect { client.list_topics }.to raise_error(described_class::Error) { |e|
        expect(e.instance_variables.map { |v| e.instance_variable_get(v).to_s }.join).not_to include(api_key)
      }
    end
  end
end
