require "test_helper"

class AdminRouteIntegrityTest < ActionDispatch::IntegrationTest
  test "finance resources do not expose unimplemented show routes" do
    assert_raises(ActionController::RoutingError) do
      Rails.application.routes.recognize_path("/admin/finance_categories/1", method: :get)
    end

    assert_raises(ActionController::RoutingError) do
      Rails.application.routes.recognize_path("/admin/finance_transactions/1", method: :get)
    end
  end

  test "finance categories can be edited and deleted, but have no page of their own" do
    assert_equal "update", Rails.application.routes.recognize_path("/admin/finance_categories/1", method: :patch)[:action]
    assert_equal "destroy", Rails.application.routes.recognize_path("/admin/finance_categories/1", method: :delete)[:action]
    assert_raises(ActionController::RoutingError) do
      Rails.application.routes.recognize_path("/admin/finance_categories/1", method: :post)
    end
  end
end
