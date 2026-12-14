# frozen_string_literal: true

module RedmineWorkHours
  # Abwesenheits-Tickets einer Person: Tickets, auf die sie Urlaub und
  # Krankheit bucht. Stunden darauf zählen als erfüllte Arbeitszeit, aber
  # nicht als Arbeit an einem Projekt. Liegt wie die Arbeitszeit in den
  # Einstellungen der Person; ändern darf sie die Person selbst und ein Admin.
  class Absence
    PREFERENCE_KEY = :work_hours_absence_issue_ids
    MAX_ISSUES = 30

    def initialize(user)
      @user = user
    end

    def issue_ids
      Array(@user.pref[PREFERENCE_KEY]).map(&:to_i).select(&:positive?).uniq
    end

    def any?
      issue_ids.any?
    end

    # Für das Eingabefeld: "#2108, #5500"
    def text
      issue_ids.map { |id| "##{id}" }.join(', ')
    end

    # Die Tickets, soweit der Betrachter sie sehen darf (zur Kontrolle unter
    # dem Feld)
    def issues(viewer)
      return [] unless any?

      Issue.visible(viewer).where(id: issue_ids).sort_by { |issue| issue_ids.index(issue.id) }
    end

    # Eingabe wie "#2108, 5500" oder "2108 5500"; es bleiben nur Nummern
    # vorhandener Tickets. Leer: Einstellung weg.
    def update(input)
      ids = input.to_s.scan(/\d+/).map(&:to_i).select(&:positive?).uniq.first(MAX_ISSUES)
      existing = Issue.where(id: ids).pluck(:id)
      kept = ids & existing
      @user.pref[PREFERENCE_KEY] = kept.presence
      @user.pref.save
    end
  end
end
