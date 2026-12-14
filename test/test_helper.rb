# frozen_string_literal: true

require File.expand_path('../../../test/test_helper', __dir__)

module RedmineWorkHours
  module TestHelper
    FIXTURES = %i[
      projects users email_addresses user_preferences members member_roles roles
      issues issue_statuses trackers projects_trackers enabled_modules enumerations
      time_entries issue_categories versions workflows custom_fields custom_values
      custom_fields_projects custom_fields_trackers groups_users
    ].freeze

    def create_issue(project: Project.find(1), subject: nil)
      Issue.create!(project: project, tracker: project.trackers.first, author: User.find(2),
                    subject: subject || "Testticket #{SecureRandom.hex(3)}", status: IssueStatus.find(1),
                    priority: IssuePriority.default || IssuePriority.first)
    end

    def create_time_entry(user, issue, hours:, spent_on:)
      TimeEntry.create!(project: issue.project, issue: issue, user: user, author: user, hours: hours,
                        spent_on: spent_on, activity: TimeEntryActivity.shared.active.first)
    end

    # Meine Seite eines Benutzers nur mit diesen Blöcken
    def my_page_blocks(user, *blocks)
      user.pref.my_page_layout = { 'top' => blocks.map(&:to_s) }
      user.pref.save!
    end

    def full_week(user)
      RedmineWorkHours::Schedule.new(user).update('1' => '8', '2' => '8', '3' => '8', '4' => '8', '5' => '8')
    end
  end
end
