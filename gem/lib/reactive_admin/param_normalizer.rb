module ReactiveAdmin
  # Gives submitted params the shape a browser's post of the classic form would have, so every client
  # behaves like classic whatever it sends for a blank or structured value. Only params that match a
  # field of the form are touched, and each is judged by that field's declared control.
  class ParamNormalizer
    # Browsers have no blank for these: a checkbox is on or off, a file is chosen or not, a multi-select
    # holds a list.
    KEPT = %w[boolean file html multiselect checkboxes].freeze
    ROW = /\[(?:\d+|__INDEX__)\]/
    INDEX = /\A\d+\z/

    # `permitted` returns the host's strong parameters for the request.
    def self.call(params, sections, permitted: nil) = new(sections, permitted).call(params)

    def initialize(sections, permitted)
      @permitted = permitted
      fields = sections.flat_map { fields_in(it) }.select { it[:param] }
      @controls = fields.to_h { [shape(it[:param].delete_suffix("[]")), it[:control]] }
      @summarized = sections.flat_map { summarized_in(it) }.to_set
    end

    # An unselected radio posts nothing; any other blank control posts an empty string.
    def call(node, path = [], row = nil)
      node.keys.each do |name|
        here = [*path, name]
        control = @controls[shape(bracketed(here))]
        value = node[name]
        summarized = @summarized.include?([shape(bracketed(here)), row])
        if control == "json" then json(node, name, value, here, summarized)
        elsif summarized && (value.nil? || value == "") then node.delete(name)
        elsif value.is_a?(ActionController::Parameters) then call(value, here, INDEX.match?(name) ? value["id"]&.to_s : row)
        elsif control == "radio" then node.delete(name) if value.nil? || value == ""
        elsif value.nil? && control && !KEPT.include?(control) then node[name] = ""
        end
      end
    end

    private

    def fields_in(section)
      return section[:fields] || [] unless section[:kind] == "has_many"

      [*section[:records].to_a.flat_map { it[:fields] }, *section[:template_fields]]
    end

    # Summarized fields by shape and row id: rows of one has_many share shapes but not summaries.
    def summarized_in(section)
      return (section[:fields] || []).select { it[:summary] }.map { [shape(it[:param]), nil] } unless section[:kind] == "has_many"

      section[:records].to_a.flat_map { |record| record[:fields].select { it[:summary] }.map { [shape(it[:param]), record[:id]] } }
    end

    # `a[b][3][c]` and `a[b][__INDEX__][c]` are the same field in different rows.
    def shape(param) = param.gsub(ROW, "[#]")

    def bracketed(path) = path.first + path.drop(1).map { "[#{it}]" }.join

    # A textarea posts JSON text, which a host takes as a scalar `permit_params` attribute and parses.
    # A host that permits `attr: {}` wants the structure, so it keeps one and parses JSON text into one. A summarized field was never
    # sent its value, so blank means the client didn't load it: the stored value stays.
    def json(node, name, value, path, summarized)
      if summarized && (value.nil? || value == "") then node.delete(name)
      elsif value.nil? then node[name] = ""
      elsif value.is_a?(String) then node[name] = parse(value) if dropped?(path)
      elsif !kept?(path) then node[name] = JSON.generate(plain(value))
      end
    end

    # JSON text (a multipart upload's only way to send one) that the host's permit would drop as text, because it
    # permits the structure; kept as text when it isn't JSON, so the permit drops it as before.
    def parse(text)
      parsed = JSON.parse(text)
      (parsed.is_a?(Hash) || parsed.is_a?(Array)) ? parsed : text
    rescue JSON::ParserError
      text
    end

    # Only when the host's strong parameters are known and drop the text; unknown, the text stays as before.
    def dropped?(path)
      @permitted && !kept?(path) && !@allowed.nil?
    end

    # Whether the host's strong parameters keep the value as submitted.
    def kept?(path)
      @allowed = @permitted&.call unless defined?(@allowed)
      !@allowed&.dig(*path).nil?
    rescue
      false
    end

    def plain(value)
      case value
      when ActionController::Parameters then value.to_unsafe_h.transform_values { plain(it) }
      when Array then value.map { plain(it) }
      else value
      end
    end
  end
end
