class Avo::Actions::Test::ClearName < Avo::BaseAction
  self.name = "Clear name"

  def handle(query:, **)
    query.each { |record| record.update!(name: "") }
  end
end
