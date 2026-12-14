# frozen_string_literal: true

# Darstellung für die Blöcke von Work Hours. Auch für andere Plugins gedacht,
# die eine Übersicht einbinden (Partial work_hours/overview): dort
# `helper WorkHoursHelper` im Controller und das Stylesheet `work_hours`.
module WorkHoursHelper
  # Stunden wie in Redmine formatiert („1:30 h“ bzw. „1.50 h“, je nach
  # Einstellung „Zeitspannenformat“)
  def work_hours_duration(hours)
    l_hours_short(hours)
  end

  # Wo Arbeitszeit und Abwesenheits-Tickets einer Person gepflegt werden:
  # eigene in „Mein Konto“, fremde (nur Admins) in der Benutzerverwaltung
  def work_hours_account_path(person, own)
    own ? my_account_path(anchor: 'work-hours') : edit_user_path(person, anchor: 'work-hours')
  end

  def work_hours_day_abbr(date)
    ::I18n.t('date.abbr_day_names')[date.wday]
  end

  def work_hours_day_range(start, finish)
    format = l(:date_format_work_hours_day)
    "#{::I18n.l(start, format: format)}–#{::I18n.l(finish, format: format)}"
  end

  # Name eines Anteils: Hauptprojekt oder „Abwesend“
  def work_hours_share_name(share)
    share.absent ? l(:label_work_hours_absent) : share.project&.name.to_s
  end

  # Fläche eines Anteils: Projektfarbe (redmine_project_icons), sonst neutral;
  # Abwesenheit schraffiert (Klasse)
  def work_hours_fill(share, style = nil)
    styles = [style, (share.color.present? && !share.absent ? "background-color: #{share.color}" : nil)].compact
    content_tag(:span, '', class: "wh-fill#{' wh-fill-absent' if share.absent}", style: styles.join('; ').presence,
                           title: "#{work_hours_share_name(share)} #{work_hours_duration(share.hours)}")
  end

  # Abweichung vom Ziel in Worten: „passt“, „passt · 0:30 h mehr“, „8:00 h zu wenig“
  def work_hours_gap(summary)
    gap = summary.gap
    return l(:label_work_hours_on_target) if gap.abs < 0.01

    text = l(gap.negative? ? :label_work_hours_short : :label_work_hours_over, hours: work_hours_duration(gap.abs))
    summary.off_target? ? text : "#{l(:label_work_hours_on_target)} · #{text}"
  end

  # Balken über die ganze Breite: gebucht nach Anteilen, Strich beim Ziel
  def work_hours_total_bar(summary)
    scale = [summary.target, summary.total].max * 1.1
    return content_tag(:span, '', class: 'wh-bar', 'aria-hidden': 'true') unless scale.positive?

    fills = summary.shares.map { |share| work_hours_fill(share, "flex: #{share.hours.round(2)} 0 0") }
    content_tag(:span, class: 'wh-bar', 'aria-hidden': 'true') do
      safe_join([
        content_tag(:span, safe_join(fills), class: 'wh-bar-fill', style: "width: #{(summary.total * 100 / scale).round(1)}%"),
        (content_tag(:i, '', class: 'wh-bar-target', style: "left: #{(summary.target * 100 / scale).round(1)}%") if summary.target.positive?)
      ].compact)
    end
  end

  # Säulen je Tag: gebucht nach Anteilen, Strich beim Tagesziel
  def work_hours_day_columns(summary)
    scale = [summary.daily_target, summary.days.map(&:hours).max.to_f].max
    items = summary.days.map do |day|
      fills = scale.positive? ? day.segments.map { |share| work_hours_fill(share, "height: #{(share.hours * 100 / scale).round(1)}%") } : []
      target = if day.target.positive? && scale.positive?
                 # höchstens so hoch, dass die Linie am oberen Rand der Säule sichtbar bleibt
                 content_tag(:i, '', class: 'wh-day-target',
                                     style: "bottom: min(#{[(day.target * 100.0 / scale).round, 100].min}%, calc(100% - 2px))")
               end
      title = format_date(day.date)
      title += " · #{l(:label_work_hours_day_target, hours: work_hours_duration(day.target))}" if day.target.positive?
      content_tag(:li, class: "wh-day#{' wh-day-today' if day.today}") do
        safe_join([
          content_tag(:span, day.hours.positive? ? format_hours(day.hours) : '–', class: 'wh-day-hours'),
          content_tag(:span, safe_join(fills + [target].compact), class: 'wh-day-bar', 'aria-hidden': 'true'),
          content_tag(:span, work_hours_day_abbr(day.date), class: 'wh-day-name', title: title)
        ])
      end
    end
    content_tag(:ol, safe_join(items), class: 'wh-days', 'aria-label': l(:label_work_hours_week_chart))
  end

  # Liste der Anteile: Farbe, Name, Balken, Stunden, Prozent der Arbeit
  def work_hours_share_list(summary)
    top = summary.shares.map(&:hours).max.to_f
    rows = summary.shares.map do |share|
      percent = summary.percent_of_work(share)
      content_tag(:li, class: 'wh-share') do
        safe_join([
          content_tag(:span, safe_join([work_hours_fill(share), work_hours_share_name(share)]), class: 'wh-share-name'),
          content_tag(:span, work_hours_fill(share, "width: #{top.positive? ? (share.hours * 100 / top).round(1) : 0}%"),
                      class: 'wh-meter', 'aria-hidden': 'true'),
          content_tag(:span, work_hours_duration(share.hours), class: 'wh-share-hours'),
          content_tag(:span, percent ? "#{percent} %" : '', class: 'wh-share-percent')
        ])
      end
    end
    content_tag(:ul, safe_join(rows), class: 'wh-shares')
  end

  # Aufgewendete Zeit einer Person im Zeitraum (Redmines Liste, gefiltert)
  def work_hours_entries_path(person, start, finish)
    time_entries_path(set_filter: 1, f: %w[spent_on user_id], op: { spent_on: '><', user_id: '=' },
                      v: { spent_on: [start.iso8601, finish.iso8601], user_id: [person.id.to_s] })
  end
end
