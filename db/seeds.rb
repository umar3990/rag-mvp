# This file should ensure the existence of records required to run the application in every environment (production,
# development, test). The code here should be idempotent so that it can be executed at any point in every environment.
# The data can then be loaded with the bin/rails db:seed command (or created alongside the database with db:setup).

unless Rails.env.local?
  puts "Skipping seeds - Rails.env.local? is false (this data is dev/test only)."
  return
end

organization = Organization.find_or_create_by!(name: "Acme Test Co")

document = organization.documents.find_by(title: "Support FAQ")
if document.nil?
  document = organization.documents.create!(
    title: "Support FAQ",
    file: {
      io: StringIO.new(<<~TEXT),
        Refund Policy

        We offer full refunds within 30 days of purchase for any unused
        product. Refunds are issued to the original payment method within
        5-7 business days of approval. Opened software licenses are not
        eligible for a refund once activated.

        Shipping Policy

        Standard shipping takes 5-7 business days within the continental
        US. Expedited shipping (2-3 business days) is available at
        checkout for an additional fee. We do not currently ship
        internationally.

        Support Hours

        Our support team is available Monday through Friday, 9am-5pm EST,
        excluding public holidays. Email support@acmetestco.example
        typically receives a response within one business day.
      TEXT
      filename: "support-faq.txt",
      content_type: "text/plain"
    }
  )
end

# Run inline rather than relying on the enqueued background job's timing -
# seeds should finish with real chunks/embeddings present, deterministically.
DocumentProcessingJob.perform_now(document)

puts "Seeded organization ##{organization.id} (#{organization.name}) - " \
     "document ##{document.id} with #{document.chunks.count} chunks"
