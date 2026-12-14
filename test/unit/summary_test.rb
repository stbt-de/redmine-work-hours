# frozen_string_literal: true

require File.expand_path('../test_helper', __dir__)

class SummaryTest < ActiveSupport::TestCase
  include RedmineWorkHours::TestHelper

  fixtures(*FIXTURES)

  def setup
    @user = User.find(2) # jsmith, Manager in Projekt 1
    @dlopper = User.find(3) # Developer in Projekt 1
    User.current = @user
    TimeEntry.where(user_id: [@user.id, @dlopper.id]).delete_all
  end

  # --- Woche ----------------------------------------------------------------

  def test_woche_summiert_je_tag
    issue = Issue.find(1)
    start = RedmineWorkHours::Calendar.week_start(@user.today)
    create_time_entry(@user, issue, hours: 2, spent_on: start)
    create_time_entry(@user, issue, hours: 1.5, spent_on: start)
    create_time_entry(@user, issue, hours: 3, spent_on: start - 1) # Vorwoche

    week = RedmineWorkHours::WeekSummary.new(@user)
    assert_in_delta 3.5, week.total
    assert_in_delta 3.5, week.days.first.hours
    assert_equal [Project.find(1), 3.5], week.top_project
  end

  def test_freie_tage_nur_mit_buchung
    with_settings non_working_week_days: %w[6 7], start_of_week: '1' do
      week = RedmineWorkHours::WeekSummary.new(@user)
      assert_equal (1..5).to_a, week.days.map { |day| day.date.cwday }

      # Gebucht am Samstag: Samstag und Sonntag erscheinen beide
      create_time_entry(@user, Issue.find(1), hours: 1, spent_on: week.start + 5)
      week = RedmineWorkHours::WeekSummary.new(@user)
      assert_equal (1..7).to_a, week.days.map { |day| day.date.cwday }
    end
  end

  def test_woche_vor_und_zurueck
    with_settings start_of_week: '1' do
      current = RedmineWorkHours::WeekSummary.new(@user)
      create_time_entry(@user, Issue.find(1), hours: 2, spent_on: current.previous_start + 1)

      previous = RedmineWorkHours::WeekSummary.new(@user, date: current.previous_start.iso8601)
      assert_not previous.current?
      assert_equal current.start - 7, previous.start
      assert_in_delta 2, previous.total
      assert_in_delta 0, current.total
      assert_equal current.start, RedmineWorkHours::WeekSummary.new(@user, date: 'kein-datum').start
      assert_equal 1, RedmineWorkHours::WeekSummary.new(@user, date: '2026-01-01').number
    end
  end

  def test_stunden_eines_anderen_mitarbeiters
    start = RedmineWorkHours::Calendar.week_start(@user.today)
    create_time_entry(@dlopper, Issue.find(1), hours: 4, spent_on: start)

    assert_includes RedmineWorkHours::WeekSummary.selectable_users(@user), @dlopper
    assert_equal @user, RedmineWorkHours::WeekSummary.selectable_users(@user).first
    person = RedmineWorkHours::WeekSummary.resolve_user(@user, @dlopper.id.to_s)
    assert_in_delta 4, RedmineWorkHours::WeekSummary.new(@user, user: person).total
  end

  def test_fremde_stunden_nur_mit_recht
    create_time_entry(@dlopper, Issue.find(1), hours: 4, spent_on: @user.today)
    Role.find_each { |role| role.remove_permission!(:view_time_entries) }

    # Nicht wählbar: zurück auf den Betrachter …
    assert_equal @user, RedmineWorkHours::WeekSummary.resolve_user(@user, @dlopper.id.to_s)
    # … und auch direkt übergeben keine fremden Stunden
    assert_in_delta 0, RedmineWorkHours::WeekSummary.new(@user, user: @dlopper).total
  end

  def test_wochenziel_mit_komma_und_standard
    with_settings non_working_week_days: %w[6 7] do
      assert_in_delta 37.5, RedmineWorkHours::WeekSummary.new(@user, target: '37,5').target
      assert_in_delta 40, RedmineWorkHours::WeekSummary.new(@user, target: '').target
      assert_in_delta 40, RedmineWorkHours::WeekSummary.new(@user, target: '-3').target
    end
  end

  # Arbeitszeit je Wochentag: Ziel ist die Summe, freie Tage nach der Person
  def test_arbeitszeit_je_wochentag
    with_settings non_working_week_days: %w[6 7], start_of_week: '1' do
      RedmineWorkHours::Schedule.new(@user).update('1' => '8', '2' => '8', '3' => '7,5', '4' => '8', '5' => '', '6' => '4')
      week = RedmineWorkHours::WeekSummary.new(@user, target: '40')
      assert week.scheduled?
      assert_in_delta 35.5, week.target
      assert_equal [1, 2, 3, 4, 6], week.days.map { |day| day.date.cwday }
      assert_in_delta 7.5, week.days.third.target
      assert_in_delta 8, week.daily_target

      # Alles leer: Einstellung weg, wieder das Wochenziel des Blocks
      RedmineWorkHours::Schedule.new(@user).update('1' => '0')
      week = RedmineWorkHours::WeekSummary.new(@user.reload, target: '30')
      assert_not week.scheduled?
      assert_in_delta 30, week.target
      assert_in_delta 6, week.days.first.target
    end
  end

  def test_arbeitszeit_kappt_unsinnige_werte
    RedmineWorkHours::Schedule.new(@user).update('1' => '30', '2' => '-4', '3' => 'abc', '9' => '8')
    assert_equal({ 1 => 24.0, 2 => 0.0, 3 => 0.0, 4 => 0.0, 5 => 0.0, 6 => 0.0, 7 => 0.0 },
                 RedmineWorkHours::Schedule.new(@user.reload).hours)
  end

  def test_arbeitszeit_aendern_nur_selbst_oder_admin
    assert RedmineWorkHours::Schedule.editable?(@user, @user)
    assert_not RedmineWorkHours::Schedule.editable?(@user, @dlopper)
    assert RedmineWorkHours::Schedule.editable?(User.find(1), @dlopper)
  end

  # --- Hauptprojekte und Abwesenheit ----------------------------------------

  # Projekt 3 ist Unterprojekt von Projekt 1: zählt zum Hauptprojekt
  def test_unterprojekt_zaehlt_zum_hauptprojekt
    with_settings start_of_week: '1' do
      full_week(@user)
      start = RedmineWorkHours::Calendar.week_start(@user.today)
      create_time_entry(@user, Issue.find(1), hours: 3, spent_on: start)
      create_time_entry(@user, create_issue(project: Project.find(3)), hours: 2, spent_on: start)

      week = RedmineWorkHours::WeekSummary.new(@user)
      assert_equal [[Project.find(1), 5.0]], week.shares.map { |share| [share.project, share.hours] }
      assert_equal [5.0], week.days.first.segments.map(&:hours)
      assert_equal 100, week.percent_of_work(week.shares.first)
    end
  end

  def test_abwesenheit_zaehlt_als_erfuellt_aber_nicht_als_projekt
    with_settings start_of_week: '1' do
      full_week(@user)
      holiday = create_issue(subject: 'Urlaub')
      RedmineWorkHours::Absence.new(@user).update("##{holiday.id}")
      start = RedmineWorkHours::Calendar.week_start(@user.today)
      create_time_entry(@user, Issue.find(1), hours: 8, spent_on: start)
      (1..4).each { |offset| create_time_entry(@user, holiday, hours: 8, spent_on: start + offset) }

      week = RedmineWorkHours::WeekSummary.new(@user.reload)
      assert_in_delta 40, week.total
      assert_in_delta 32, week.absent_hours
      assert_in_delta 8, week.worked_hours
      assert_in_delta 0, week.missing
      assert_not week.off_target?
      assert_equal [false, true], week.shares.map(&:absent)
      assert_equal [Project.find(1), 8.0], week.top_project
      assert_nil week.percent_of_work(week.shares.last)
      assert week.days.second.segments.first.absent
    end
  end

  def test_fehlende_zeit_in_stunden_und_prozent
    with_settings start_of_week: '1' do
      full_week(@user)
      start = RedmineWorkHours::Calendar.week_start(@user.today)
      create_time_entry(@user, Issue.find(1), hours: 8, spent_on: start)
      create_time_entry(@user, Issue.find(1), hours: 10, spent_on: start + 1)

      week = RedmineWorkHours::WeekSummary.new(@user)
      assert_in_delta 22, week.missing
      assert_equal 55, week.missing_percent
      assert week.off_target?
      assert_in_delta 0, week.days.second.missing
      assert_in_delta 8, week.days.third.missing
    end
  end

  # Zeitraum über mehrere Wochen (z. B. ein Planungszeitraum)
  def test_zeitraum_ueber_zwei_wochen
    with_settings start_of_week: '1' do
      full_week(@user)
      start = RedmineWorkHours::Calendar.week_start(@user.today)
      summary = RedmineWorkHours::Summary.new(@user, from: start - 7, to: start + 6)
      assert_in_delta 80, summary.target
      assert_equal 10, summary.days.size
    end
  end

  def test_abwesenheits_tickets_nur_vorhandene_nummern
    issue = create_issue
    absence = RedmineWorkHours::Absence.new(@user)
    absence.update("##{issue.id}, 999999, abc #{issue.id}")
    assert_equal [issue.id], RedmineWorkHours::Absence.new(@user.reload).issue_ids
    assert_equal "##{issue.id}", RedmineWorkHours::Absence.new(@user).text

    RedmineWorkHours::Absence.new(@user).update('')
    assert_empty RedmineWorkHours::Absence.new(@user.reload).issue_ids
  end

  # --- Zeiten im Team -------------------------------------------------------

  def test_team_zeigt_ohne_angabe_die_vorwoche
    with_settings start_of_week: '1' do
      last_week = RedmineWorkHours::Calendar.week_start(@user.today) - 7
      create_time_entry(@dlopper, Issue.find(1), hours: 6, spent_on: last_week)
      create_time_entry(@dlopper, Issue.find(1), hours: 2, spent_on: @user.today)

      team = RedmineWorkHours::TeamWeek.new(@user, user_ids: [@dlopper.id.to_s])
      assert team.last_week?
      assert_equal last_week, team.start
      assert_equal [@dlopper], team.users
      assert_in_delta 6, team.total
      assert_not RedmineWorkHours::TeamWeek.new(@user, date: @user.today.iso8601).last_week?
    end
  end

  def test_team_ohne_auswahl_alle_waehlbaren_und_keine_fremden
    stranger = User.generate!
    team = RedmineWorkHours::TeamWeek.new(@user, user_ids: [stranger.id.to_s])
    assert_not_includes team.users, stranger
    assert_includes team.users, @user
    assert_includes team.users, @dlopper
  end

  # --- Zeit je Hauptprojekt -------------------------------------------------

  def test_jahresanteile_je_person_und_je_projekt
    year = @user.today.year
    day = Date.new(year, 1, 2)
    TimeEntry.where(spent_on: Date.new(year, 1, 1)..Date.new(year, 12, 31)).delete_all
    other = Project.create!(name: 'Zweites Hauptprojekt', identifier: "second-#{SecureRandom.hex(3)}", tracker_ids: [1],
                            enabled_module_names: %w[issue_tracking time_tracking])
    Member.create!(project: other, principal: @user, roles: [Role.find(1)])
    create_time_entry(@user, Issue.find(1), hours: 30, spent_on: day)
    create_time_entry(@user, create_issue(project: Project.find(3)), hours: 30, spent_on: day)
    create_time_entry(@user, create_issue(project: other), hours: 40, spent_on: day)
    create_time_entry(@dlopper, Issue.find(1), hours: 20, spent_on: day)
    holiday = create_issue(subject: 'Urlaub')
    RedmineWorkHours::Absence.new(@dlopper).update(holiday.id.to_s)
    create_time_entry(@dlopper, holiday, hours: 16, spent_on: day)

    shares = RedmineWorkHours::YearShares.new(@user, user_ids: [@user.id, @dlopper.id].map(&:to_s))
    assert_equal year, shares.year
    assert_equal [@user, @dlopper], shares.users
    main, second = shares.rows
    assert_equal [Project.find(1), [60.0, 20.0]], [main.project, main.hours]
    assert_equal [100.0, 20.0], shares.user_totals
    assert_equal [0.0, 16.0], shares.absences
    assert_equal [60, 100], [shares.percent(main, 0, 'person'), shares.percent(main, 1, 'person')]
    assert_equal [75, 25], [shares.percent(main, 0, 'project'), shares.percent(main, 1, 'project')]
    assert_equal 40, shares.percent(second, 0, 'person')
    assert_equal 67, shares.team_percent(main)
  end

  def test_jahr_nur_im_bereich_der_buchungen
    current = @user.today.year
    assert_equal current, RedmineWorkHours::YearShares.new(@user, year: (current + 3).to_s).year
    assert_equal current, RedmineWorkHours::YearShares.new(@user, year: 'abc').year
    assert_nil RedmineWorkHours::YearShares.new(@user).next_year
  end
end
