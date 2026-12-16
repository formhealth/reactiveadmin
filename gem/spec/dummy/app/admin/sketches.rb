ActiveAdmin.register Sketch do
  menu false

  permit_params :title, :weight

  filter :title
  filter :body, as: :datalist, collection: %w[Alpha Beta]
  filter :title_cont, as: :datalist, collection: -> { Sketch.distinct.order(:title).pluck(:title) }
  filter :id, as: :datalist, collection: -> { Sketch.order(:title) }
  filter :weight, as: :pick_one, collection: [1, 2, 3]

  form partial: "form"
end
