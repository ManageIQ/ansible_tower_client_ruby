module AnsibleTowerClient
  # A core base class for JSON wrapper classes. The original data can be a JSON
  # string or a hash parsed from JSON string. Similar to OpenStruct, it exposes
  # accessors based on key names. Nested hashes are converted to models too.
  class HashModel
    NESTED_MODEL_LOCK = Mutex.new
    private_constant :NESTED_MODEL_LOCK

    class << self
      private

      # Should setter methods be automatically created?
      #
      # Default to true, to be overridden by subclasses.
      #
      def generate_writer?
        true
      end

      # Should values of this attribute be excluded from converting to model objects
      #
      # Default to false, to be overridden by subclasses.
      #
      def attr_excluded?(_attr_name)
        false
      end
    end

    def initialize(json_or_hash)
      raw_hash = json_or_hash.kind_of?(Hash) ? json_or_hash : JSON.parse(json_or_hash)
      @attribute_keys = {}
      @data = raw_hash.to_h do |key, value|
        name = key_to_attribute(key).gsub(/\W/, '_')
        register_attribute(name, key)
        [key, convert_value(name, value)]
      end
    end

    def [](key)
      @data[key]
    end

    def to_h
      Hash[@data.collect { |key, value| [key, value_to_hash(value)] }]
    end

    alias_method :to_hash, :to_h

    def to_json
      to_h.to_json
    end

    alias_method :to_s, :to_json

    def inspect
      string = "<#{self.class} "
      string << @data.collect { |key, value| "#{key_to_attribute(key)}=#{value.inspect}" }.join(", ")
      string << ">"
    end

    def ==(other)
      return false unless other.kind_of?(HashModel)
      to_h == other.to_h
    end

    alias_method :eql?, :==

    private

    def key_to_attribute(key)
      key.to_s.underscore
    end

    # Two responses of the same type can expose different keys and relations.
    def register_attribute(name, key)
      name = "_#{name}" if self.class.method_defined?(name) || self.class.private_method_defined?(name)
      @attribute_keys[name.to_sym] ||= key
      @attribute_keys["#{name}=".to_sym] ||= key if self.class.send(:generate_writer?)
    end

    def respond_to_missing?(name, include_private = false)
      @attribute_keys&.key?(name) || super
    end

    def method_missing(name, *args)
      return super unless @attribute_keys&.key?(name)

      operation = name.end_with?('=') ? :[]= : :[]
      @data.public_send(operation, @attribute_keys[name], *args)
    end

    def convert_value(name, value)
      return value if self.class.send(:attr_excluded?, name)

      case value
      when Array
        value.collect do |elem|
          elem.kind_of?(Hash) ? hash_to_model(name.camelize.singularize, elem) : elem
        end
      when Hash
        hash_to_model(name.camelize, value)
      else
        value
      end
    end

    def value_to_hash(value)
      case value
      when HashModel, Hash then value.to_h
      when Array           then value.collect { |elem| elem.kind_of?(HashModel) ? elem.to_h : elem }
      else                      value
      end
    end

    def hash_to_model(klass_name, hash)
      nested_model_class(klass_name, HashModel).new(hash)
    end

    # Preserve the named nested classes without racing to define the same constant.
    def nested_model_class(name, superclass)
      NESTED_MODEL_LOCK.synchronize do
        if self.class.const_defined?(name, false)
          self.class.const_get(name, false)
        else
          self.class.const_set(name, Class.new(superclass))
        end
      end
    end
  end
end
