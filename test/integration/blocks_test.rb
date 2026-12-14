# frozen_string_literal: true

require File.expand_path('../test_helper', __dir__)

# Blöcke auf „Meine Seite“ und die Felder in „Mein Konto“
class BlocksTest < Redmine::IntegrationTest
  include RedmineWorkHours::TestHelper

  fixtures(*FIXTURES)

  def setup
    @user = User.find(2) # jsmith
    @dlopper = User.find(3)
    log_user('jsmith', 'jsmith')
  end

  def test_bloecke_stehen_zur_auswahl
    get '/my/page'
    %w[my_week team_hours project_shares].each do |block|
      assert_select "select#block-select option[value=#{block}]"
    end
  end

  # Vorhandene Anordnung aus Dashboard Blocks / Time Autopilot: gleicher Blockname
  def test_vorhandener_block_wochenstunden_bleibt
    my_page_blocks(@user, :my_week)
    get '/my/page'
    assert_select '#block-my_week .wh-days'
    assert_select 'link[href*="work_hours"]'
  end

  def test_wochenziel_einstellen
    my_page_blocks(@user, :my_week)
    post '/my/page', params: { settings: { my_week: { target_hours: '32' } } }, xhr: true
    assert_response :success
    get '/my/page'
    assert_select '#block-my_week .wh-total', text: /32/
    assert_select '#block-my_week a[href=?]', '/my/account#work-hours'
  end

  # Arbeitszeit je Wochentag: in Mein Konto, gespeichert unter dem bisherigen Schlüssel
  def test_arbeitszeit_in_mein_konto
    get '/my/account'
    assert_select '#work-hours input[name=?]', 'work_hours[5]'

    put '/my/account', params: { user: { firstname: @user.firstname }, pref: { time_zone: '' },
                                 work_hours: { '1' => '8', '2' => '8', '3' => '8', '4' => '8', '5' => '6', '6' => '', '7' => '' } }
    assert_redirected_to '/my/account'
    assert_equal '6.0', @user.reload.pref[:dashboard_blocks_work_hours]['5'].to_s

    get '/my/account'
    assert_select '#work-hours input[name=?][value=?]', 'work_hours[5]', '6'

    my_page_blocks(@user, :my_week)
    get '/my/page'
    assert_select '#block-my_week .wh-total', text: /38/
    assert_select '#block-my_week .wh-day-target', minimum: 5
  end

  def test_abwesenheits_tickets_in_mein_konto
    holiday = create_issue(subject: 'Urlaub Smith')
    put '/my/account', params: { user: { firstname: @user.firstname }, pref: { time_zone: '' },
                                 absence_issues: "##{holiday.id}, 999999" }
    assert_equal [holiday.id], RedmineWorkHours::Absence.new(@user.reload).issue_ids

    get '/my/account'
    assert_select '#work_hours_absence_issues[value=?]', "##{holiday.id}"
    assert_select '#work-hours-absence a[href=?]', "/issues/#{holiday.id}", text: /Urlaub Smith/
  end

  def test_konto_speichern_ohne_felder_laesst_alles_stehen
    full_week(@user)
    issue = create_issue
    RedmineWorkHours::Absence.new(@user).update(issue.id.to_s)
    put '/my/account', params: { user: { firstname: @user.firstname }, pref: { time_zone: '' } }
    assert_equal '8.0', @user.reload.pref[:dashboard_blocks_work_hours]['1'].to_s
    assert_equal [issue.id], RedmineWorkHours::Absence.new(@user).issue_ids
  end

  def test_fremde_einstellungen_nur_als_admin
    issue = create_issue
    put "/users/#{@dlopper.id}", params: { user: { firstname: @dlopper.firstname }, work_hours: { '1' => '2' },
                                           absence_issues: issue.id.to_s }
    assert_nil @dlopper.reload.pref[:dashboard_blocks_work_hours]
    assert_empty RedmineWorkHours::Absence.new(@dlopper).issue_ids

    reset!
    log_user('admin', 'admin')
    get "/users/#{@dlopper.id}/edit"
    assert_select '#work-hours input[name=?]', 'work_hours[1]'
    put "/users/#{@dlopper.id}", params: { user: { firstname: @dlopper.firstname }, work_hours: { '1' => '4', '2' => '4' },
                                           absence_issues: issue.id.to_s }
    assert_equal '4.0', @dlopper.reload.pref[:dashboard_blocks_work_hours]['1'].to_s
    assert_equal [issue.id], RedmineWorkHours::Absence.new(@dlopper).issue_ids

    reset!
    log_user('jsmith', 'jsmith')
    my_page_blocks(@user, :my_week)
    post '/my/page', params: { settings: { my_week: { user_id: @dlopper.id.to_s } } }, xhr: true
    get '/my/page'
    assert_select '#block-my_week .wh-total', text: /8/
    assert_select '#block-my_week .wh-fixed', text: /#{@dlopper.name}/
  end

  def test_woche_wechseln_und_mitarbeiter_waehlen
    my_page_blocks(@user, :my_week)
    get '/my/page'
    assert_select '#block-my_week select[name=?] option[value=?]', 'settings[my_week][user_id]', @dlopper.id.to_s

    previous = RedmineWorkHours::Calendar.week_start(@user.today) - 7
    post '/my/page', params: { my_week_start: previous.iso8601, settings: { my_week: { user_id: @dlopper.id.to_s } } },
                     xhr: true
    assert_response :success
    assert_includes response.body, previous.iso8601
    assert_includes response.body, 'wh-jump'
  end

  def test_woche_mehrfach_mit_eigener_person
    my_page_blocks(@user)
    post '/my/add_block', params: { block: 'my_week' }, xhr: true
    post '/my/add_block', params: { block: 'my_week__1' }, xhr: true
    assert_equal %w[my_week my_week__1], @user.reload.pref.my_page_layout.values.flatten.grep(/my_week/).sort
  end

  def test_zeiten_im_team_zeigt_vorwoche_je_person
    with_settings start_of_week: '1' do
      full_week(@dlopper)
      last_week = RedmineWorkHours::Calendar.week_start(@user.today) - 7
      TimeEntry.where(user_id: @dlopper.id).delete_all
      create_time_entry(@dlopper, Issue.find(1), hours: 8, spent_on: last_week)
      my_page_blocks(@user, :team_hours)
      post '/my/page', params: { settings: { team_hours: { user_ids: ['', @dlopper.id.to_s] } } }, xhr: true
      assert_response :success

      get '/my/page'
      assert_select '#block-team_hours .wh-person', 1
      assert_select '#block-team_hours .wh-person-name', text: /#{@dlopper.name}/
      assert_select '#block-team_hours .wh-person-gap.wh-off'
      assert_select '#block-team_hours .wh-person .wh-share', 1
      assert_select '#block-team_hours .wh-person .wh-day', 5
      assert_select '#block-team_hours button[name=team_hours_start][value=?]', (last_week - 7).iso8601
      assert_select '#block-team_hours .wh-jump', 0

      post '/my/page', params: { team_hours_start: (last_week - 7).iso8601, settings: { team_hours: { shown: '1' } } }, xhr: true
      assert_response :success
      assert_includes response.body, 'wh-jump'
      # Die Auswahl der Personen bleibt beim Blättern
      assert_equal ['', @dlopper.id.to_s], @user.reload.pref.my_page_settings('team_hours')[:user_ids]
    end
  end

  def test_zeit_je_hauptprojekt_mit_lesart
    year = @user.today.year
    TimeEntry.where(spent_on: Date.new(year, 1, 1)..Date.new(year, 12, 31)).delete_all
    create_time_entry(@user, Issue.find(1), hours: 30, spent_on: Date.new(year, 1, 2))
    create_time_entry(@dlopper, Issue.find(1), hours: 10, spent_on: Date.new(year, 1, 2))
    my_page_blocks(@user, :project_shares)
    post '/my/page', params: { settings: { project_shares: { user_ids: ['', @user.id.to_s, @dlopper.id.to_s] } } }, xhr: true

    get '/my/page'
    assert_select '#block-project_shares .wh-table tbody tr', 1
    assert_select '#block-project_shares .wh-table thead th', 4
    assert_select '#block-project_shares .wh-table tbody td .wh-cell-percent', text: '100 %', count: 3
    assert_select '#block-project_shares .wh-switch-option[aria-pressed=true][value=person]'

    post '/my/page', params: { settings: { project_shares: { mode: 'project' } } }, xhr: true
    get '/my/page'
    assert_select '#block-project_shares .wh-switch-option[aria-pressed=true][value=project]'
    assert_select '#block-project_shares .wh-table tbody td .wh-cell-percent', text: '75 %'
    assert_select '#block-project_shares .wh-table tbody td .wh-cell-percent', text: '25 %'
  end

  # Andere Plugins hängen sich unter die Wochenstunden (z. B. Time Autopilot)
  def test_wochenstunden_bieten_hook_fuer_andere_plugins
    listener = Class.new(Redmine::Hook::ViewListener) do
      def view_work_hours_my_week_bottom(context = {})
        "<p class=\"test-hook\">#{context[:week].number}</p>".html_safe
      end
    end
    my_page_blocks(@user, :my_week)
    get '/my/page'
    assert_select '#block-my_week .test-hook'
  ensure
    Redmine::Hook.clear_listeners if listener
    Redmine::Hook.add_listener(RedmineWorkHours::Hooks)
  end

  def test_stylesheet_nur_wo_es_gebraucht_wird
    get '/projects/ecookbook'
    assert_select 'link[href*="work_hours"]', 0
  end
end
