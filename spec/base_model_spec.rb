describe AnsibleTowerClient::BaseModel do
  let(:api) { double("api") }
  let(:hash) do
    {
      "name"            => "jeff",
      "address"         => { "street" => "22 charlotte rd"},
      "serialized_json" => { "key" => "value"}.to_json,
      "serialized_yaml" => { "key" => "value"}.to_yaml,
      ":Special$ Key3"  => { "key" => "value"}
    }
  end

  context ".initialize" do
    shared_examples_for "validate new object" do
      it ".new" do
        instance = described_class.new(api, json_or_hash)
        expect(instance).to                be_kind_of(described_class)
        expect(instance.name).to           eq("jeff")
        expect(instance.address).to        be_kind_of(described_class)
        expect(instance.address.street).to eq("22 charlotte rd")
        expect(instance._special__key3).to be_kind_of(AnsibleTowerClient::BaseModel::SpecialKey3)
      end
    end

    context "with a hash" do
      let(:json_or_hash) { hash }
      include_examples "validate new object"
    end

    context "with json" do
      let(:json_or_hash) { hash.to_json }
      include_examples "validate new object"
    end

    it "doesn't define related attributes" do
      hash_with_relations = hash.merge("host" => 1, "related" => {"host" => "http://example.com/hosts/1"})
      instance            = described_class.new(api, hash_with_relations)

      expect(instance).to_not     respond_to(:host)
      expect(instance.host_id).to eq(1)
    end

    context "when the same key is sometimes a relation" do
      let(:model) { Class.new(described_class) }
      let(:with_relation) { {"credential" => 6, "related" => {"credential" => "/api/v1/credentials/6/"}} }

      it "does not add ID accessors to existing instances" do
        plain = model.new(api, "credential" => nil)
        linked = model.new(api, with_relation.to_json)

        expect(plain.credential).to be_nil
        expect(plain).not_to respond_to(:credential_id)
        expect(plain).not_to respond_to(:credential_id=)
        expect(plain.inspect).to include("credential=nil")
        expect(linked).not_to respond_to(:credential)
        expect(linked).not_to respond_to(:credential=)
        expect(linked.credential_id).to eq(6)
      end

      it "does not treat the key as an ID on later instances" do
        linked = model.new(api, with_relation)
        plain = model.new(api, "credential" => "local")

        expect(plain.credential).to eq("local")
        expect(plain).not_to respond_to(:credential_id)
        expect(plain).not_to respond_to(:related)
        expect(linked).not_to respond_to(:credential)
        linked.credential_id = 7
        expect(linked.to_h["credential"]).to eq(7)
        expect(linked.inspect).to include("credential_id=7")
      end

      it "keeps nested attributes and their original keys local to each response" do
        first = model.new(api, "items" => [with_relation])
        second = model.new(api, "items" => [{:credential => "local"}])

        expect(first.items.first.dup.credential_id).to eq(6)
        expect(first.items.first).not_to respond_to(:credential)
        expect(second.items.first).not_to respond_to(:credential_id)
        second.items.first.credential = "changed"
        expect(second.to_h).to eq("items" => [{:credential => "changed"}])
      end
    end

    it "preserves model methods when response keys collide with them" do
      instance = described_class.new(api, "api" => "value")
      expect(instance.api).to equal(api)
      expect(instance._api).to eq("value")
      expect { instance.unknown }.to raise_error(NoMethodError)
    end
  end

  context "hashify turns a string into a hash" do
    subject { described_class.new(api, hash) }

    it "with JSON" do
      expect(subject.serialized_json).to           be_kind_of(String)
      expect(subject.hashify(:serialized_json)).to be_kind_of(Hash)
    end

    it "with YAML" do
      expect(subject.serialized_yaml).to           be_kind_of(String)
      expect(subject.hashify(:serialized_yaml)).to be_kind_of(Hash)
    end
  end
end
