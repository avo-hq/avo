shared_context "with isolated plugin manager" do
  # Avo.boot rebuilds Avo's managers, and an example's stubbed hooks leave out what the real plugins register.
  # The plugin manager is rebuilt in place, so the example gets a throwaway one. The rest is put back as it was.
  around { |example| with_isolated_avo_boot { example.run } }

  def with_isolated_avo_boot
    avo_state = Avo.instance_variables.to_h { |name| [name, Avo.instance_variable_get(name)] }
    Avo.instance_variable_set(:@plugin_manager, Avo::PluginManager.new)
    yield
  ensure
    avo_state.each { |name, value| Avo.instance_variable_set(name, value) }
  end
end

shared_context "has_admin_user" do
  let(:admin) { create :user, roles: {admin: true} }

  before :each do
    # Because Current runs on threads it won't work as expected in tests.
    # We need to simulate it.
    allow(Avo::Current).to receive(:context).and_return({
      foo: "bar",
      user: admin,
      params: {}
    })
  end
end

shared_context "with a destroyable join record" do
  # The dummy's `raise_test_error` before_destroy exists to prove other specs go
  # through `destroy`. Detach specs need the destroy to actually land, so they
  # can tell which join row Avo picked.
  def without_destroy_callback
    TeamMembership.skip_callback(:destroy, :before, :raise_test_error, raise: false)
    yield
  ensure
    TeamMembership.set_callback(:destroy, :before, :raise_test_error, if: -> { Rails.env.test? })
  end
end
