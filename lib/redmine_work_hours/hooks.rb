# frozen_string_literal: true

module RedmineWorkHours
  # Stylesheet auf „Meine Seite“, in „Mein Konto“ und in der
  # Benutzerverwaltung; Arbeitszeit und Abwesenheits-Tickets in den
  # Einstellungen der Person
  class Hooks < Redmine::Hook::ViewListener
    render_on :view_my_account_preferences, partial: 'work_hours/account_fields'
    render_on :view_users_form_preferences, partial: 'work_hours/account_fields'

    def view_layouts_base_html_head(context = {})
      controller = context[:controller]
      return '' unless controller.is_a?(MyController) || controller.is_a?(UsersController)

      stylesheet_link_tag('work_hours', plugin: 'redmine_work_hours')
    end
  end
end
