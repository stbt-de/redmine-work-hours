# frozen_string_literal: true

module RedmineWorkHours
  # Hauptprojekt eines Projekts aus Sicht des Betrachters: der oberste
  # Vorfahr, den er sehen darf (Redmines Projektbaum als Nested Set: A ist
  # Vorfahr von B, wenn A.lft <= B.lft und A.rgt >= B.rgt). Buchungen auf
  # Unterprojekte zählen so zum Hauptprojekt, ohne Namen unsichtbarer
  # Projekte zu verraten. Die Farbe kommt aus redmine_project_icons, wenn das
  # Plugin installiert ist.
  class MainProjects
    def initialize(viewer)
      @viewer = viewer
      @main = {}
    end

    # Hauptprojekt zu einer Projekt-ID; nil, wenn es das Projekt nicht gibt
    def for(project_id)
      return @main[project_id] if @main.key?(project_id)

      project = Project.find_by(id: project_id)
      @main[project_id] = project && (visible.select { |other| other.lft <= project.lft && other.rgt >= project.rgt }
                                             .min_by(&:lft) || project)
    end

    def color(project)
      return nil unless project && defined?(RedmineProjectIcons::Resolver)

      RedmineProjectIcons::Resolver.effective(project)&.color.presence
    end

    private

    def visible
      @visible ||= Project.visible(@viewer).to_a
    end
  end
end
