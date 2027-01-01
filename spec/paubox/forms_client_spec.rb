# frozen_string_literal: true

require 'spec_helper'
require './spec/helpers/form_helper'

RSpec.configure do |c|
  c.include Helpers::FormHelper
end

RSpec.describe Paubox::FormsClient do
  let(:client)  { described_class.new }
  let(:form_id) { Helpers::FormHelper::FORM_ID }
  let(:get_url)  { "https://api.paubox.com/v1/forms/public/form_data/#{form_id}" }
  let(:post_url) { "https://api.paubox.com/v1/forms/api/forms/#{form_id}/submissions" }

  describe '#initialize' do
    it 'uses default host, protocol, and base' do
      expect(client.instance_variable_get(:@host)).to eq 'api.paubox.com'
      expect(client.instance_variable_get(:@protocol)).to eq 'https://'
      expect(client.instance_variable_get(:@base)).to eq '/v1/forms'
    end

    it 'allows host, protocol, and base override' do
      custom = described_class.new(host: 'localhost:3000', protocol: '', base: '')
      expect(custom.instance_variable_get(:@host)).to eq 'localhost:3000'
      expect(custom.instance_variable_get(:@protocol)).to eq ''
      expect(custom.instance_variable_get(:@base)).to eq ''
    end
  end

  describe '#get_form' do
    it 'makes GET request to the correct URL' do
      stub_request(:get, get_url)
        .to_return(status: 200, body: sample_form_response.to_json,
                   headers: { 'Content-Type' => 'application/json' })

      client.get_form(form_id)

      expect(a_request(:get, get_url)).to have_been_made.once
    end

    it 'returns a Paubox::Form' do
      stub_request(:get, get_url)
        .to_return(status: 200, body: sample_form_response.to_json,
                   headers: { 'Content-Type' => 'application/json' })

      form = client.get_form(form_id)

      expect(form).to be_a(Paubox::Form)
      expect(form.title).to eq 'Patient Intake Form'
      expect(form.active?).to be true
    end
  end

  describe '#submit_form' do
    it 'makes POST request to the correct URL' do
      stub_request(:post, post_url).to_return(status: 201)

      client.submit_form(form_id, form_data: sample_form_data)

      expect(a_request(:post, post_url)).to have_been_made.once
    end

    it 'sends form_data in the request body' do
      stub_request(:post, post_url).to_return(status: 201)

      client.submit_form(form_id, form_data: sample_form_data)

      expect(a_request(:post, post_url).with(body: { form_data: sample_form_data }.to_json))
        .to have_been_made.once
    end

    it 'includes attachments when provided' do
      stub_request(:post, post_url).to_return(status: 201)

      client.submit_form(form_id, form_data: sample_form_data, attachments: sample_attachments)

      expected_body = { form_data: sample_form_data, attachments: sample_attachments }.to_json
      expect(a_request(:post, post_url).with(body: expected_body)).to have_been_made.once
    end

    it 'omits attachments key when empty' do
      stub_request(:post, post_url).to_return(status: 201)

      client.submit_form(form_id, form_data: sample_form_data)

      expect(a_request(:post, post_url).with { |req| !req.body.include?('attachments') })
        .to have_been_made.once
    end

    it 'returns the HTTP response' do
      stub_request(:post, post_url).to_return(status: 201)

      response = client.submit_form(form_id, form_data: sample_form_data)

      expect(response.code).to eq 201
    end
  end

  describe '#submit_form on a form that requires hCaptcha' do
    let(:required) { '{"message":"This form needs an hCaptcha check.","code":"captcha_required"}' }
    let(:sent) { [] }

    def submit(api_key, *answers)
      stub_request(:post, post_url).to_return do |req|
        sent << [req.headers['Authorization'], req.body]
        status, body = answers.shift
        { status: status, body: body }
      end
      described_class.new(api_key: api_key).submit_form(form_id, form_data: sample_form_data)
    end

    it 'keeps the key back from an ordinary form' do
      expect(submit('key', [201, '']).code).to eq 201
      expect(sent.map(&:first)).to eq [nil]
    end

    it 'sends the same response again with the key' do
      expect(submit('key', [422, required], [201, '']).code).to eq 201
      expect(sent.map(&:first)).to eq [nil, 'Bearer key']
      expect(sent.map(&:last).uniq.length).to eq 1
    end

    it 'raises when the key cannot access the form' do
      expect { submit('key', [422, required], [422, required]) }
        .to raise_error(Paubox::FormsClient::Error) { |e| expect(e.response_body).to eq required }
      expect(sent.length).to eq 2
    end

    ['', ' '].each do |api_key|
      it "does not try again with api_key #{api_key.inspect}" do
        expect { submit(api_key, [422, required]) }.to raise_error(Paubox::FormsClient::Error)
        expect(sent.length).to eq 1
      end
    end

    [[422, '{"message":"x","code":"captcha_failed"}'], [422, 'plain text'], [422, ''],
     [404, '{"code":"captcha_required"}']].each do |answer|
      it "does not send the key after #{answer.inspect}" do
        expect { submit('key', answer) }.to raise_error(Paubox::FormsClient::Error)
        expect(sent.map(&:first)).to eq [nil]
      end
    end
  end
end
