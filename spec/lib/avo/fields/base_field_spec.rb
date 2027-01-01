require "rails_helper"

RSpec.describe Avo::Fields::BaseField, type: :model do
  let(:product_resource) { Avo::Resources::Product.new(view: Avo::ViewInquirer.new(:show)) }

  def build_field(id, **args)
    described_class.new(id, **args).hydrate(resource: product_resource, view: Avo::ViewInquirer.new(:show))
  end

  it "reuses a callable formatter with each field's own value and context" do
    formatter = Class.new(Avo::Callable) do
      def call
        @label ||= "#{field.id}: #{value.downcase}"
      end
    end
    product = Product.new(title: "Notebook", description: "Lined")

    expect(build_field(:title, format_using: formatter).hydrate(record: product).value).to eq "title: notebook"
    expect(build_field(:description, format_using: formatter).hydrate(record: product).value).to eq "description: lined"
  end

  describe "#visible?" do
    it "runs the formatter once per blank check" do
      calls = 0
      field = build_field(:title, hide_if_blank: :show, format_using: -> { calls += 1 })

      expect(field).to be_visible
      expect(calls).to eq 1
    end
  end

  describe "hide_on and show_on" do
    let(:views) { %i[index show new edit] }

    def visible_views(field) = views.select { |view| field.visible_in_view?(view:) }

    it "take :all inside an array" do
      field = described_class.new(:title, hide_on: [:all])
      expect(visible_views(field)).to be_empty

      field.show_on([:all])
      expect(visible_views(field)).to eq views
    end
  end

  describe "#translation_key" do
    it "returns the resource-scoped key by default when a resource is present" do
      field = build_field(:title)

      expect(field.translation_key).to eq "avo.resource_translations.product.fields.title"
    end

    it "returns the shared key when no resource is present" do
      field = described_class.new(:title)

      expect(field.translation_key).to eq "avo.field_translations.title"
    end

    it "returns an explicit translation_key when provided" do
      field = build_field(:title, translation_key: "custom.translation.key")

      expect(field.translation_key).to eq "custom.translation.key"
    end
  end

  describe "#shared_translation_key" do
    it "returns the shared field translation key" do
      field = build_field(:title)

      expect(field.shared_translation_key).to eq "avo.field_translations.title"
    end
  end

  describe "#resource_scoped_translation_key" do
    it "returns the resource-scoped field translation key" do
      field = build_field(:title)

      expect(field.resource_scoped_translation_key).to eq "avo.resource_translations.product.fields.title"
    end

    it "returns nil when no resource is present" do
      field = described_class.new(:title)

      expect(field.resource_scoped_translation_key).to be_nil
    end

    it "builds the resource's key once however often the field is labelled" do
      allow(product_resource).to receive(:translation_key).and_call_original
      field = build_field(:title)

      10.times { field.name }

      expect(product_resource).to have_received(:translation_key).once
    end

    it "follows the resource the field is hydrated with" do
      field = build_field(:title)
      field.resource_scoped_translation_key

      field.hydrate(resource: Avo::Resources::Post.new(view: Avo::ViewInquirer.new(:show)))

      expect(field.resource_scoped_translation_key).to eq "avo.resource_translations.post.fields.title"
    end
  end

  describe "#name" do
    around do |example|
      I18n.with_locale(:en) do
        I18n.backend.store_translations(
          :en,
          avo: {
            resource_translations: {
              product: {
                fields: {
                  title: {
                    one: "Product title",
                    other: "Product titles"
                  }
                }
              }
            },
            field_translations: {
              title: {
                one: "Title",
                other: "Titles"
              }
            }
          }
        )

        example.run
      end
    end

    it "prefers the resource-scoped translation" do
      field = build_field(:title)

      expect(field.name).to eq "Product title"
    end

    it "falls back to the shared field translation" do
      I18n.backend.store_translations(
        :en,
        avo: {
          resource_translations: {
            product: {
              fields: {}
            }
          },
          field_translations: {
            description: {
              one: "Description",
              other: "Descriptions"
            }
          }
        }
      )

      field = build_field(:description)

      expect(field.name).to eq "Description"
    end

    it "skips a resource-scoped key with invalid pluralization data and uses the shared fallback" do
      I18n.backend.store_translations(
        :en,
        avo: {
          resource_translations: {
            product: {
              fields: {
                subtitle: {
                  other: "Product subtitles"
                }
              }
            }
          },
          field_translations: {
            subtitle: {
              one: "Subtitle",
              other: "Subtitles"
            }
          }
        }
      )

      field = build_field(:subtitle)

      expect(field.name).to eq "Subtitle"
    end

    it "falls back to the humanized field id when no translations exist" do
      field = build_field(:sku_code)

      expect(field.name).to eq "Sku code"
    end

    it "uses an explicit translation_key without resource or shared fallbacks" do
      I18n.backend.store_translations(
        :en,
        custom: {
          field: {
            one: "Custom label",
            other: "Custom labels"
          }
        }
      )

      field = build_field(:title, translation_key: "custom.field")

      expect(field.name).to eq "Custom label"
    end
  end

  describe "#name with model attribute translations" do
    around do |example|
      I18n.with_locale(:en) do
        I18n.backend.store_translations(
          :en,
          activerecord: {
            attributes: {
              product: {
                category: {
                  one: "Product kind",
                  other: "Product kinds"
                }
              }
            }
          },
          attributes: {
            sizes: "Available sizes"
          }
        )

        example.run
      end
    ensure
      I18n.backend.reload!
    end

    it "uses the model's activerecord attribute translation" do
      expect(build_field(:category).name).to eq "Product kind"
      expect(build_field(:category).plural_name).to eq "Product kinds"
    end

    it "uses the global attributes translation" do
      expect(build_field(:sizes).name).to eq "Available sizes"
    end

    it "keeps the humanized id when the model has no translation" do
      expect(build_field(:sku_code).name).to eq "Sku code"
    end

    it "lets an explicit translation_key win" do
      I18n.backend.store_translations(:en, custom: {category: "Custom category"})

      expect(build_field(:category, translation_key: "custom.category").name).to eq "Custom category"
    end

    it "keeps the humanized id when an explicit translation_key is missing" do
      expect(build_field(:category, translation_key: "custom.missing").name).to eq "Category"
    end

    # Rails apps label nested attributes with a Hash under attributes.<association>,
    # which fails pluralization when looked up as this field's own label.
    it "keeps the humanized id when the attributes key holds a Hash" do
      I18n.backend.store_translations(:en, attributes: {address: {street: "Street"}})

      expect(build_field(:address).name).to eq "Address"
    end

    it "skips the lookup when model_attribute_translations is off" do
      allow(Avo.configuration).to receive(:model_attribute_translations).and_return(false)

      expect(build_field(:category).name).to eq "Category"
    end

    it "lets an avo field translation win" do
      I18n.backend.store_translations(:en, avo: {resource_translations: {product: {fields: {category: "Avo category"}}}})

      expect(build_field(:category).name).to eq "Avo category"
    end

    it "skips the lookup when the field has no resource" do
      expect(described_class.new(:category).name).to eq "Category"
    end
  end

  describe "#plural_name" do
    around do |example|
      I18n.with_locale(:en) do
        I18n.backend.store_translations(
          :en,
          avo: {
            resource_translations: {
              product: {
                fields: {
                  title: {
                    one: "Product title",
                    other: "Product titles"
                  }
                }
              }
            },
            field_translations: {
              title: {
                one: "Title",
                other: "Titles"
              }
            }
          }
        )

        example.run
      end
    end

    it "prefers the resource-scoped plural translation" do
      field = build_field(:title)

      expect(field.plural_name).to eq "Product titles"
    end

    it "falls back to the shared plural field translation" do
      I18n.backend.store_translations(
        :en,
        avo: {
          resource_translations: {
            product: {
              fields: {}
            }
          },
          field_translations: {
            description: {
              one: "Description",
              other: "Descriptions"
            }
          }
        }
      )

      field = build_field(:description)

      expect(field.plural_name).to eq "Descriptions"
    end
  end

  describe "#tooltip and #label_tooltip" do
    it "are nil by default" do
      field = build_field(:title)

      expect(field.tooltip).to be_nil
      expect(field.label_tooltip).to be_nil
    end

    it "return strings as given" do
      field = build_field(:title, tooltip: "Shown on the invoice", label_tooltip: "Public name")

      expect(field.tooltip).to eq "Shown on the invoice"
      expect(field.label_tooltip).to eq "Public name"
    end

    it "run blocks with the record, resource, view and field in scope" do
      field = described_class.new(:title,
        tooltip: -> { "#{record.class.name} #{field.id} on #{view}" },
        label_tooltip: -> { "#{resource.route_key} table" })
        .hydrate(record: Product.new, resource: product_resource, view: Avo::ViewInquirer.new(:index))

      expect(field.tooltip).to eq "Product title on index"
      expect(field.label_tooltip).to eq "products table"
    end
  end

  describe "#tooltip_anchor" do
    it "hugs the value by default" do
      expect(build_field(:title).tooltip_anchor).to eq :inline
    end

    it "fills the row for fields whose value does" do
      %w[area code easy_mde location progress_bar files].each do |type|
        field = "Avo::Fields::#{type.camelize}Field".constantize.new(:body)

        expect(field.tooltip_anchor).to eq(:block), "expected #{type} to anchor as a block"
      end
    end
  end

  describe "#value_format" do
    it "is stated by the built-in rich text fields" do
      expect(Avo::Fields::TrixField.new(:body).value_format).to eq "HTML"
      expect(Avo::Fields::TiptapField.new(:body).value_format).to eq "HTML"
      expect(Avo::Fields::EasyMdeField.new(:body).value_format).to eq "Markdown"
    end

    it "is nil for a field that states none" do
      expect(Avo::Fields::TextField.new(:title).value_format).to be_nil
    end

    it "takes the field's own option over its type's" do
      field = Avo::Fields::TrixField.new(:body, value_format: "HTML. Keep the existing tags.")

      expect(field.value_format).to eq "HTML. Keep the existing tags."
    end

    it "is inherited by a custom field type and can be stated by one" do
      inheriting = Class.new(Avo::Fields::TrixField)
      stating = Class.new(described_class) { self.value_format = "Markdown" }

      expect(inheriting.new(:body).value_format).to eq "HTML"
      expect(stating.new(:body).value_format).to eq "Markdown"
      expect(described_class.new(:body).value_format).to be_nil
    end
  end

  # Ruby warns once a class's instances take 8 instance variable layouts ("reached 8 shape variations").
  it "keeps one instance variable layout, whichever memos run first and whatever hydrate sets" do
    on_show = build_field(:title)
    on_show.table_header_label
    on_show.type

    on_index = described_class.new(:title, width: 50).hydrate(resource: product_resource, user: :admin)
    on_index.type
    on_index.attribute_id
    on_index.table_header_label

    expect(on_show.instance_variables).to eq on_index.instance_variables
  end

  describe "#fill_field" do
    before { Avo::Current.resource_manager = Avo::Resources::ResourceManager.build }

    it "fills text, belongs_to and files fields and skips an attribute the record lacks, without listing its methods" do
      user = create :user
      project = Project.new
      allow(project).to receive(:methods).and_call_original
      resource = Avo::Resources::Project.new(record: project, view: Avo::ViewInquirer.new(:new), user:)
      resource.detect_fields
      params = ActionController::Parameters.new(name: "Probe", user_id: user.to_param, files: [""]).permit!

      resource.fill_record(project, params)

      expect(project.name).to eq "Probe"
      expect(project.user).to eq user
      expect(project).not_to have_received(:methods)
      expect { described_class.new(:not_on_project).fill_field(project, "not_on_project", "x", params) }
        .not_to change { project.attributes }
    end
  end
end
