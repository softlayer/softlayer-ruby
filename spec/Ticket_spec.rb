#--
# Copyright (c) 2014 SoftLayer Technologies, Inc. All rights reserved.
#
# For licensing information see the LICENSE.md file in the project root.
#++

$LOAD_PATH << File.expand_path(File.join(File.dirname(__FILE__), "../lib"))

require 'rubygems'
require 'softlayer_api'
require 'rspec'

require 'spec_helper'

describe SoftLayer::Ticket do
  before (:each) do
    SoftLayer::Ticket.instance_eval { @ticket_subjects = nil }
  end

	it "retrieves ticket subjects from API once" do
    fakeTicketSubjects = fixture_from_json("ticket_subjects")

	  mock_client = SoftLayer::Client.new(:username => "fakeuser", :api_key=> 'fakekey')
    allow(mock_client).to receive(:[]) do |service_name|
      expect(service_name).to eq :Ticket_Subject

      mock_service = SoftLayer::Service.new("SoftLayer_Ticket_Subject", :client => mock_client)
      expect(mock_service).to receive(:getAllObjects).once.and_return(fakeTicketSubjects)
      expect(mock_service).to_not receive(:call_softlayer_api_with_params)

      mock_service
    end

    expect(SoftLayer::Ticket.ticket_subjects(mock_client)).to be(fakeTicketSubjects)

    # call for the subjects again which should NOT re-request them from the client
    # (so :getAllObjects on the service should not be called again)
    expect(SoftLayer::Ticket.ticket_subjects(mock_client)).to be(fakeTicketSubjects)
	end

  it "raises an error if you try to get ticket subjects with no client" do
    SoftLayer::Client.default_client = nil
    expect {SoftLayer::Ticket.ticket_subjects() }.to raise_error(RuntimeError)
  end

  it "identifies itself with the ticket service" do
    fake_ticket_data = fixture_from_json("test_tickets").first

	  mock_client = SoftLayer::Client.new(:username => "fakeuser", :api_key=> 'fakekey')
    allow(mock_client).to receive(:[]) do |service_name|
      expect(service_name).to eq :Ticket
      mock_service = SoftLayer::Service.new("SoftLayer_Ticket", :client => mock_client)

      # mock out call_softlayer_api_with_params so the service doesn't actually try to
      # communicate with the api endpoint
      allow(mock_service).to receive(:call_softlayer_api_with_params)

      mock_service
    end

    fake_ticket = SoftLayer::Ticket.new(mock_client, fake_ticket_data)
    ticket_service = fake_ticket.service
    expect(ticket_service.server_object_id).to eq(12345)
    expect(ticket_service.target.service_name).to eq "SoftLayer_Ticket"
  end

  # Returns a client whose :Ticket service records the parameters of the
  # API call it is asked to make (and returns the given data) instead of
  # talking to the API endpoint.
  def mock_ticket_client(call_result = nil)
    recorded_call = { :parameters => nil, :args => nil }

    mock_client = SoftLayer::Client.new(:username => "fakeuser", :api_key => 'fakekey')
    allow(mock_client).to receive(:[]) do |service_name|
      expect(service_name).to eq :Ticket
      mock_service = SoftLayer::Service.new("SoftLayer_Ticket", :client => mock_client)

      allow(mock_service).to receive(:call_softlayer_api_with_params) do |method_name, parameters, args|
        recorded_call[:method_name] = method_name
        recorded_call[:parameters] = parameters
        recorded_call[:args] = args
        call_result
      end

      mock_service
    end

    [mock_client, recorded_call]
  end

  # The names of the properties requested directly under the root of an
  # object mask string.
  def root_mask_property_names(mask_string)
    parsed_mask = SoftLayer::ObjectMaskParser.new.parse(mask_string)
    parsed_mask = parsed_mask.first if parsed_mask.kind_of?(Array)
    parsed_mask.children.collect { |child| child.name }
  end

  describe ".default_object_mask" do
    it "is an object mask string that requests the ticket priority" do
      mask = SoftLayer::Ticket.default_object_mask
      expect(mask).to be_a(String)
      expect(root_mask_property_names(mask)).to include('priority')
    end
  end

  describe ".ticket_with_id" do
    it "retrieves the ticket using the default object mask" do
      fake_ticket_data = fixture_from_json("test_tickets").first
      mock_client, recorded_call = mock_ticket_client(fake_ticket_data)

      ticket = SoftLayer::Ticket.ticket_with_id(12345, :client => mock_client)

      expect(recorded_call[:method_name]).to eq :getObject
      expect(recorded_call[:parameters].server_object_id).to eq 12345
      expect(root_mask_property_names(recorded_call[:parameters].server_object_mask)).to include('priority')
      expect(ticket.id).to eq 12345
    end
  end

  describe "#softlayer_properties" do
    it "retrieves the ticket using the default object mask" do
      fake_ticket_data = fixture_from_json("test_tickets").first
      mock_client, recorded_call = mock_ticket_client(fake_ticket_data)
      fake_ticket = SoftLayer::Ticket.new(mock_client, fake_ticket_data)

      fake_ticket.softlayer_properties

      expect(recorded_call[:method_name]).to eq :getObject
      expect(recorded_call[:parameters].server_object_id).to eq 12345
      expect(root_mask_property_names(recorded_call[:parameters].server_object_mask)).to include('priority')
    end
  end

  describe ".create_standard_ticket" do
    let(:ticket_options) do
      {
        :title => "A fake ticket",
        :body => "The body of a fake ticket",
        :subject_id => 1022,
        :assigned_user_id => 67890
      }
    end

    it "sends the priority in the ticket template when one is given" do
      mock_client, recorded_call = mock_ticket_client({ 'id' => 12345 })

      SoftLayer::Ticket.create_standard_ticket(ticket_options.merge(:client => mock_client, :priority => 1))

      expect(recorded_call[:method_name]).to eq :createStandardTicket
      template, contents = recorded_call[:args]
      expect(template['priority']).to eq 1
      expect(template['subjectId']).to eq 1022
      expect(template['contents']).to eq "The body of a fake ticket"
      expect(template['assignedUserId']).to eq 67890
      expect(template['title']).to eq "A fake ticket"
      expect(contents).to eq "The body of a fake ticket"
    end

    it "leaves the priority out of the ticket template when none is given" do
      mock_client, recorded_call = mock_ticket_client({ 'id' => 12345 })

      SoftLayer::Ticket.create_standard_ticket(ticket_options.merge(:client => mock_client))

      template = recorded_call[:args].first
      expect(template).to_not have_key('priority')
    end

    it "leaves the priority out of the ticket template when it is nil" do
      mock_client, recorded_call = mock_ticket_client({ 'id' => 12345 })

      SoftLayer::Ticket.create_standard_ticket(ticket_options.merge(:client => mock_client, :priority => nil))

      template = recorded_call[:args].first
      expect(template).to_not have_key('priority')
    end

    it "keeps a priority of 0" do
      mock_client, recorded_call = mock_ticket_client({ 'id' => 12345 })

      SoftLayer::Ticket.create_standard_ticket(ticket_options.merge(:client => mock_client, :priority => 0))

      template = recorded_call[:args].first
      expect(template['priority']).to eq 0
    end
  end
end
