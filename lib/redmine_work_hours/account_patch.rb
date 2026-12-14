# frozen_string_literal: true

module RedmineWorkHours
  # Arbeitszeit und Abwesenheits-Tickets speichern: in „Mein Konto“ (eigene)
  # und in der Benutzerverwaltung (Admins, für andere). Die Felder
  # work_hours[1..7] und absence_issues stehen im selben Formular wie Redmines
  # Einstellungen; gespeichert wird vor Redmines eigener Aktion, nur wenn die
  # Felder mitkommen.
  module AccountPatch
    def self.store(user, params)
      Schedule.new(user).update(params[:work_hours].to_unsafe_h) if params[:work_hours].respond_to?(:to_unsafe_h)
      Absence.new(user).update(params[:absence_issues]) if params.key?(:absence_issues)
    end

    module MyAccount
      def self.included(base)
        base.before_action :save_work_hours_fields, only: :account
      end

      private

      def save_work_hours_fields
        return unless request.put? || request.patch? || request.post?

        AccountPatch.store(User.current, params)
      end
    end

    module Users
      def self.included(base)
        base.before_action :save_work_hours_fields, only: :update
      end

      private

      def save_work_hours_fields
        user = User.find_by(id: params[:id])
        return unless user && Schedule.editable?(User.current, user)

        AccountPatch.store(user, params)
      end
    end
  end
end
