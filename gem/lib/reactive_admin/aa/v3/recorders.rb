module ReactiveAdmin
  module AA
    module V3
      # The Arbre elements that run a host block (`index`, `form`, `show`, `register_page`'s `content`) so the
      # recorders can capture what it builds. Each is an Element rather than a Context: a Context forwards
      # unknown methods to its html string, which would swallow helpers like `truncate` that blocks call.
      module Recorders
        class Element < ::Arbre::Element
          def self.build_in(assigns, view, *args) = ::Arbre::Context.new(assigns, view).insert_tag(self, *args)

          # Everything rendered into the context so far.
          def document_html = arbre_context.to_s

          # An element built straight into the document runs through `top_level_element`, which a
          # recorder overrides to handle that element failing on its own.
          def insert_tag(klass, *args, &)
            return super unless current_arbre_element.equal?(arbre_context)

            top_level_element(klass) { restoring_open_elements { super } }
          end

          private

          def top_level_element(_klass) = yield

          # Arbre pops the elements it was building only when their blocks return, so a raise leaves them open.
          def restoring_open_elements
            open = arbre_context.instance_variable_get(:@_current_arbre_element_buffer)
            depth = open.size
            yield
          rescue
            open.pop(open.size - depth)
            raise
          end

          def add_tag(klass, *args, &) = insert_tag(klass, *args, &)

          def open_element = current_arbre_element

          def render_within(&) = within(self, &)

          def detach(element) = element.parent&.remove_child(element)
        end

        class Form < Element
          Holder = Class.new(Element)

          private

          def add_holder(&) = add_tag(Holder, &)
        end

        class Index < Element
          private

          # AA's container for a row's action links.
          def action_links(&) = table_actions(&)
        end

        # A page's content, where AA's form component builds an Arbre form rather than calling the view helper.
        class Page < Element
          def active_admin_form_for(*args, &block)
            forms = helpers.try(:reactiveadmin_page_forms) or return super
            marker = forms.node(helpers) { helpers.active_admin_form_for(*args, &block) }
            marker ? text_node(marker) : forms.suspended { super(*args, &block) }
          end
        end
      end
    end
  end
end
