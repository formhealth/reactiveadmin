# A host's custom form input the gem has no typed control for: it renders as html, value included.
class RichTextInput < Formtastic::Inputs::TextInput
  def to_html
    input_wrapping { label_html << builder.text_area(method, input_html_options) << template.content_tag(:pre, object.public_send(method)) }
  end
end
