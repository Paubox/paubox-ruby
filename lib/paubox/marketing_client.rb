# frozen_string_literal: true

require 'erb'
require 'json'
require 'rest-client'

module Paubox
  class MarketingClient
    TIMEOUT_SECONDS        = 30
    UPLOAD_TIMEOUT_SECONDS = 300

    RESERVED_IDENTIFIERS = {
      'contacts'     => %w[imports],
      'segments'     => %w[preview metrics],
      'events'       => %w[send],
      'broadcasts'   => %w[metrics],
      'automations'  => %w[metrics],
      'suppressions' => %w[batch]
    }.freeze

    class Error < StandardError
      attr_reader :status_code, :name, :title, :server_message, :response_body

      def initialize(message, status_code: nil, name: nil, title: nil, server_message: nil, response_body: nil)
        super(message)
        @status_code    = status_code
        @name           = name
        @title          = title
        @server_message = server_message
        @response_body  = response_body
      end
    end

    attr_reader :api_key, :api_host, :api_protocol, :api_version, :upload_timeout

    def initialize(args = {})
      args = defaults.merge(args)
      @api_key        = args[:api_key]
      @api_host       = args[:api_host]
      @api_protocol   = args[:api_protocol]
      @api_version    = args[:api_version]
      @upload_timeout = args[:upload_timeout]
    end

    def list_contacts(params = {})
      get('contacts', params)
    end

    def create_contact(attrs)
      post('contacts', attrs)
    end

    def get_contact(contact)
      get(path('contacts', contact))
    end

    def update_contact(contact, attrs)
      patch(path('contacts', contact), attrs)
    end

    def delete_contact(contact)
      delete(path('contacts', contact))
    end

    def restore_contact(contact)
      post(path('contacts', contact, 'restore'))
    end

    def list_contact_segments(contact, params = {})
      get(path('contacts', contact, 'segments'), params)
    end

    def add_contact_to_segment(contact, segment_id)
      post(path('contacts', contact, 'segments', segment_id))
    end

    def remove_contact_from_segment(contact, segment_id)
      delete(path('contacts', contact, 'segments', segment_id))
    end

    def list_contact_topics(contact, params = {})
      get(path('contacts', contact, 'topics'), params)
    end

    def update_contact_topics(contact, topics)
      patch(path('contacts', contact, 'topics'), topics: topics)
    end

    def list_contact_activity(contact, params = {})
      get(path('contacts', contact, 'activity'), params)
    end

    def get_contact_engagement(contact)
      get(path('contacts', contact, 'engagement'))
    end

    def list_contact_consent_history(contact, params = {})
      get(path('contacts', contact, 'consent-history'), params)
    end

    def list_contact_properties(params = {})
      get('contact-properties', params)
    end

    def create_contact_property(attrs)
      post('contact-properties', attrs)
    end

    def get_contact_property(id)
      get(path('contact-properties', id))
    end

    def update_contact_property(id, attrs)
      patch(path('contact-properties', id), attrs)
    end

    def delete_contact_property(id)
      delete(path('contact-properties', id))
    end

    def list_contact_imports(params = {})
      get('contacts/imports', params)
    end

    def create_contact_import(attrs)
      post('contacts/imports', attrs)
    end

    def upload_contact_import(file, params = {})
      fields = params.each_with_object({}) do |(key, value), memo|
        memo[key] = value.is_a?(Hash) || value.is_a?(Array) ? value.to_json : value
      end
      request(method: :post, url: request_endpoint('contacts/imports'),
              payload: fields.merge(file: file, multipart: true), timeout: upload_timeout)
    end

    def get_contact_import(id)
      get(path('contacts/imports', id))
    end

    def preview_contact_import(id)
      get(path('contacts/imports', id, 'preview'))
    end

    def start_contact_import(id, attrs)
      post(path('contacts/imports', id, 'start'), attrs)
    end

    def list_segments(params = {})
      get('segments', params)
    end

    def create_segment(attrs)
      post('segments', attrs)
    end

    def preview_segment(attrs)
      post('segments/preview', attrs)
    end

    def get_segment_metrics(params = {})
      get('segments/metrics', params)
    end

    def get_segment(id)
      get(path('segments', id))
    end

    def update_segment(id, attrs)
      patch(path('segments', id), attrs)
    end

    def delete_segment(id)
      delete(path('segments', id))
    end

    def list_segment_contacts(id, params = {})
      get(path('segments', id, 'contacts'), params)
    end

    def add_form_to_segment(id, form_id)
      post(path('segments', id, 'forms'), form_id: form_id)
    end

    def remove_form_from_segment(id, form_id)
      delete(path('segments', id, 'forms', form_id))
    end

    def list_topics(params = {})
      get('topics', params)
    end

    def create_topic(attrs)
      post('topics', attrs)
    end

    def get_topic(id)
      get(path('topics', id))
    end

    def update_topic(id, attrs)
      patch(path('topics', id), attrs)
    end

    def delete_topic(id)
      delete(path('topics', id))
    end

    def list_events(params = {})
      get('events', params)
    end

    def create_event(attrs)
      post('events', attrs)
    end

    def send_event(attrs)
      post('events/send', attrs)
    end

    def get_event(event)
      get(path('events', event))
    end

    def update_event(event, attrs)
      patch(path('events', event), attrs)
    end

    def delete_event(event)
      delete(path('events', event))
    end

    def list_broadcasts(params = {})
      get('broadcasts', params)
    end

    def create_broadcast(attrs)
      post('broadcasts', attrs)
    end

    def get_broadcast_metrics(params = {})
      get('broadcasts/metrics', params)
    end

    def get_broadcast(id)
      get(path('broadcasts', id))
    end

    def update_broadcast(id, attrs)
      patch(path('broadcasts', id), attrs)
    end

    def delete_broadcast(id)
      delete(path('broadcasts', id))
    end

    def duplicate_broadcast(id)
      post(path('broadcasts', id, 'duplicate'))
    end

    def get_broadcast_audience(id)
      get(path('broadcasts', id, 'audience'))
    end

    def preview_broadcast(id, attrs = {})
      post(path('broadcasts', id, 'preview'), attrs)
    end

    def test_broadcast(id, attrs)
      post(path('broadcasts', id, 'test'), attrs)
    end

    def send_broadcast(id, attrs = {})
      post(path('broadcasts', id, 'send'), attrs)
    end

    def cancel_broadcast(id)
      post(path('broadcasts', id, 'cancel'))
    end

    def list_broadcast_recipients(id, type, params = {})
      raise ArgumentError, 'type is required' if type.nil? || type.to_s.empty?

      get(path('broadcasts', id, 'recipients'), (params || {}).merge(type: type))
    end

    def list_broadcast_clicked_links(id, params = {})
      get(path('broadcasts', id, 'clicked-links'), params)
    end

    def list_automations(params = {})
      get('automations', params)
    end

    def create_automation(attrs)
      post('automations', attrs)
    end

    def get_automation_metrics(params = {})
      get('automations/metrics', params)
    end

    def get_automation(id)
      get(path('automations', id))
    end

    def update_automation(id, attrs)
      patch(path('automations', id), attrs)
    end

    def delete_automation(id)
      delete(path('automations', id))
    end

    def duplicate_automation(id)
      post(path('automations', id, 'duplicate'))
    end

    def stop_automation(id, attrs = {})
      post(path('automations', id, 'stop'), attrs)
    end

    def list_automation_runs(id, params = {})
      get(path('automations', id, 'runs'), params)
    end

    def get_automation_run(id, run_id)
      get(path('automations', id, 'runs', run_id))
    end

    def list_exports(params = {})
      get('exports', params)
    end

    def create_export(attrs)
      post('exports', attrs)
    end

    def get_export(id)
      get(path('exports', id))
    end

    def list_audit_log(params = {})
      get('audit-log', params)
    end

    def get_settings
      get('settings')
    end

    def update_settings(attrs)
      patch('settings', attrs)
    end

    def list_templates(params = {})
      get('templates', params)
    end

    def create_template(attrs)
      post('templates', attrs)
    end

    def get_template(template)
      get(path('templates', template))
    end

    def update_template(template, attrs)
      patch(path('templates', template), attrs)
    end

    def delete_template(template)
      delete(path('templates', template))
    end

    def publish_template(template)
      post(path('templates', template, 'publish'))
    end

    def duplicate_template(template)
      post(path('templates', template, 'duplicate'))
    end

    def render_template(template, attrs = {})
      post(path('templates', template, 'render'), attrs)
    end

    def revert_template(template, version_id)
      post(path('templates', template, 'revert'), version_id: version_id)
    end

    def list_template_versions(template, params = {})
      get(path('templates', template, 'versions'), params)
    end

    def get_template_version(template, version_id)
      get(path('templates', template, 'versions', version_id))
    end

    def list_template_folders(params = {})
      get('template-folders', params)
    end

    def create_template_folder(attrs)
      post('template-folders', attrs)
    end

    def get_template_folder(id)
      get(path('template-folders', id))
    end

    def update_template_folder(id, attrs)
      patch(path('template-folders', id), attrs)
    end

    def delete_template_folder(id)
      delete(path('template-folders', id))
    end

    def list_suppressions(params = {})
      get('suppressions', params)
    end

    def create_suppression(attrs)
      post('suppressions', attrs)
    end

    def get_suppression(suppression)
      get(path('suppressions', suppression))
    end

    def delete_suppression(suppression)
      delete(path('suppressions', suppression))
    end

    def add_suppressions(emails:)
      post('suppressions/batch/add', emails: emails)
    end

    def remove_suppressions(emails: nil, ids: nil)
      if emails.nil? == ids.nil?
        raise ArgumentError, 'pass exactly one of emails: or ids:'
      end

      post('suppressions/batch/remove', emails.nil? ? { ids: ids } : { emails: emails })
    end

    private

    def get(endpoint, params = {})
      request(method: :get, url: with_query(request_endpoint(endpoint), params))
    end

    def post(endpoint, attrs = nil)
      request(method: :post, url: request_endpoint(endpoint), payload: attrs && attrs.to_json)
    end

    def patch(endpoint, attrs)
      request(method: :patch, url: request_endpoint(endpoint), payload: attrs.to_json)
    end

    def delete(endpoint)
      request(method: :delete, url: request_endpoint(endpoint))
    end

    def path(*parts)
      parts.each_with_index.map do |part, index|
        next part if index.even?
        if part.nil? || part.to_s.empty?
          raise ArgumentError, "#{parts[index - 1]} identifier must not be empty"
        end
        if %w[. ..].include?(part.to_s)
          raise ArgumentError, "#{parts[index - 1]} identifier must not be #{part.to_s.inspect}"
        end
        if index == 1 && RESERVED_IDENTIFIERS.fetch(parts[0], []).include?(part.to_s.downcase)
          raise ArgumentError, "#{parts[0]} identifier must not be #{part.to_s.inspect}"
        end

        ERB::Util.url_encode(part.to_s)
      end.join('/')
    end

    def with_query(url, params)
      query = (params || {}).each_with_object({}) do |(key, value), memo|
        next if value.nil?

        memo[key] = value.is_a?(Array) ? value.join(',') : value
      end
      query.empty? ? url : "#{url}?#{URI.encode_www_form(query)}"
    end

    def auth_header(payload)
      if @api_key.nil? || @api_key.to_s.empty?
        raise ArgumentError, 'api_key is required. Pass it to Paubox::MarketingClient.new(api_key: ...) ' \
                             'or set Paubox.configuration.api_key'
      end

      header = { accept: :json, Authorization: "Token token=#{@api_key}" }
      payload.is_a?(String) ? header.merge(content_type: :json) : header
    end

    def api_base_endpoint
      "#{api_protocol}#{api_host}/#{api_version}/email"
    end

    def request_endpoint(endpoint)
      "#{api_base_endpoint}/#{endpoint}"
    end

    def defaults
      { api_key: Paubox.configuration && Paubox.configuration.api_key,
        api_host: 'api.paubox.com',
        api_protocol: 'https://',
        api_version: 'v1',
        upload_timeout: UPLOAD_TIMEOUT_SECONDS }
    end

    def request(method:, url:, payload: nil, timeout: TIMEOUT_SECONDS)
      response = RestClient::Request.execute(
        method: method, url: url, payload: payload,
        headers: auth_header(payload), timeout: timeout
      )
      body = response.body.to_s
      body.empty? ? nil : JSON.parse(body)
    rescue RestClient::Exceptions::Timeout
      raise Error.new('Paubox Email API request timed out', name: 'timeout'), cause: nil
    rescue RestClient::ExceptionWithResponse => e
      raise error_from(e.response), cause: nil
    end

    def error_from(response)
      code   = response && response.code
      parsed = begin
        response && JSON.parse(response.body.to_s)
      rescue JSON::ParserError
        nil
      end
      parsed = {} unless parsed.is_a?(Hash)
      legacy = parsed['errors'].is_a?(Array) && parsed['errors'].first.is_a?(Hash) ? parsed['errors'].first : {}
      title  = legacy['title'].is_a?(String) ? legacy['title'] : nil
      name   = snake_case(parsed['name'].is_a?(String) ? parsed['name'] : title)
      Error.new(
        ['Paubox Email API error', code, name].compact.join(' '),
        status_code:    code,
        name:           name,
        title:          title,
        server_message: [parsed['message'], legacy['details']].find { |m| m.is_a?(String) && !m.empty? },
        response_body:  response && response.body
      )
    end

    def snake_case(value)
      return nil if value.nil?

      code = value.strip.downcase.gsub(/[^a-z0-9]+/, '_').gsub(/\A_+|_+\z/, '')
      code.empty? ? nil : code
    end
  end
end
