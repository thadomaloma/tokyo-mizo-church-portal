require "test_helper"

class UsersWorkflowTest < ActionDispatch::IntegrationTest
  setup do
    @current_user = users(:one)
    post user_session_path, params: {
      user: { email: @current_user.email, password: "password" }
    }
  end

  test "a super admin can create a member with an approved role" do
    assert_difference -> { User.count }, 1 do
      post admin_users_path, params: {
        user: {
          name: "New Treasurer",
          email: "new-treasurer@example.com",
          role: "treasurer",
          active: true,
          password: "secure-password",
          password_confirmation: "secure-password"
        }
      }
    end

    assert_equal "treasurer", User.find_by!(email: "new-treasurer@example.com").role
    assert_redirected_to admin_settings_path
  end

  test "an invalid member role returns a form error instead of a bad request" do
    assert_no_difference -> { User.count } do
      post admin_users_path, params: {
        user: {
          name: "No Role Member",
          email: "no-role@example.com",
          role: "",
          active: true,
          password: "secure-password",
          password_confirmation: "secure-password"
        }
      }
    end

    assert_response :unprocessable_entity
    assert_includes page_text, "Role is not included in the list"
  end

  test "a member cannot delete their own signed in account" do
    assert_no_difference -> { User.count } do
      delete admin_user_path(@current_user)
    end

    assert_redirected_to admin_settings_path
    assert_equal "You can't delete your own account.", flash[:alert]
  end

  test "a member who owns records is retained instead of causing a foreign key error" do
    member = users(:two)

    assert_no_difference -> { User.count } do
      delete admin_user_path(member)
    end

    assert_redirected_to admin_settings_path
    assert User.exists?(member.id)
    assert_match(/Cannot delete record/, flash[:alert])
  end

  test "editing a member with the password boxes left empty keeps their password" do
    member = users(:two)
    old_password = member.encrypted_password

    patch admin_user_path(member), params: {
      user: { name: "Renamed Member", email: member.email, role: member.role, active: "1", password: "", password_confirmation: "" }
    }

    assert_redirected_to admin_settings_path
    assert_equal "Renamed Member", member.reload.name
    assert_equal old_password, member.encrypted_password
  end

  test "a new member still needs a password" do
    assert_no_difference -> { User.count } do
      post admin_users_path, params: {
        user: { name: "No Password", email: "no-password@example.com", role: "treasurer", active: true, password: "", password_confirmation: "" }
      }
    end

    assert_response :unprocessable_entity
  end

  test "a super admin cannot deactivate their own signed in account" do
    patch admin_user_path(@current_user), params: {
      user: {
        name: @current_user.name,
        email: @current_user.email,
        role: @current_user.role,
        active: false
      }
    }

    assert_response :unprocessable_entity
    assert @current_user.reload.active?
    assert_includes page_text, "You can't deactivate your own account or remove your own admin access."
  end

  test "a super admin cannot remove their own administrator role" do
    patch admin_user_path(@current_user), params: {
      user: {
        name: @current_user.name,
        email: @current_user.email,
        role: "treasurer",
        active: true
      }
    }

    assert_response :unprocessable_entity
    assert @current_user.reload.super_admin?
    assert_includes page_text, "You can't deactivate your own account or remove your own admin access."
  end
end
