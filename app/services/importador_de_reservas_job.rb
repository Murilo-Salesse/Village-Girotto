require 'open-uri'
require 'icalendar'

class ImportadorDeReservasJob
  def self.run
    Cabana.find_each do |cabana|
      import_links = {}

      begin
        import_links = JSON.parse(cabana.import_links) if cabana.import_links.present?
      rescue JSON::ParserError
        next
      end

      import_links.each do |platform, url|
        begin
          ics_content = URI.parse(url).open.read
          calendars = Icalendar::Calendar.parse(ics_content)
          calendar = calendars.first
          next unless calendar

          calendar.events.each do |event|
            start_date = event.dtstart.to_date
            end_date = event.dtend.to_date - 1.day

            next if start_date < Date.current
            next if start_date > Date.current + 11.months
            end_date = start_date + 1.day if end_date <= start_date

            next if Reserva.exists?(
              start_date: start_date,
              end_date: end_date,
              origem: platform,
              cabana_id: cabana.id
            )

            user = User.find_or_create_by!(email: "#{platform}@importado.com") do |u|
              u.name = platform.capitalize
              u.telephone = "00000000#{platform.hash % 10000}"
              u.password = "password"
              u.password_confirmation = "password"
            end

            Reserva.create!(
              start_date: start_date,
              end_date: end_date,
              user: user,
              cabana: cabana,
              origem: platform,
              payment_status: 'paid',
              total_price: 0.0,
              observation: "Importado via #{platform.capitalize} - #{cabana.name}"
            )
          end

        rescue => e
          Rails.logger.error "Erro ao importar reservas para cabana #{cabana.id} (#{platform}): #{e.message}"
        end
      end
    end
  end
end
