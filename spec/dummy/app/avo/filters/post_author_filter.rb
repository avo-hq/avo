class Avo::Filters::PostAuthorFilter < Avo::Filters::SelectFilter
  self.name = "Author"
  self.searchable = true

  def apply(request, query, value)
    query.where(user_id: value)
  end

  def search_options(query)
    options_for User.where("first_name ILIKE :q OR last_name ILIKE :q OR email ILIKE :q", q: "%#{User.sanitize_sql_like(query)}%").limit(10)
  end

  def selected_options(values)
    options_for User.where(id: values)
  end

  private

  def options_for(users)
    users.to_h { |user| [user.id, user.name] }
  end
end
