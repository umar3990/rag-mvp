# This file should ensure the existence of records required to run the application in every environment (production,
# development, test). The code here should be idempotent so that it can be executed at any point in every environment.
# The data can then be loaded with the bin/rails db:seed command (or created alongside the database with db:setup).

unless Rails.env.local?
  puts "Skipping seeds - Rails.env.local? is false (this data is dev/test only)."
  return
end

organization = Organization.find_or_create_by!(name: "Acme Test Co")

# Three distinct topic areas on purpose - a single document can't exercise
# retrieval's ability to discriminate between topics, and one of these
# (Product Specs) deliberately includes numeric-lookup facts, a known weak
# spot for semantic embedding search, for honest eval coverage later.
seed_documents = {
  "Support FAQ" => <<~TEXT,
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

  "Employee Handbook" => <<~TEXT,
    Vacation Policy

    Full-time employees accrue 15 days of paid time off per year,
    accrued monthly. Unused PTO carries over up to 5 days into the next
    calendar year; anything beyond that is forfeited.

    Remote Work Policy

    Employees may work remotely up to 3 days per week with manager
    approval. Fully remote arrangements require VP sign-off and are
    evaluated case by case.

    Expense Reimbursement

    Business expenses are reimbursed within 10 business days of a
    submitted, itemized receipt via the expense portal. Expenses over
    $500 require pre-approval.
  TEXT

  "Product Specs" => <<~TEXT
    Storage and Memory

    The device ships with 64GB of internal storage and 8GB of RAM,
    non-expandable.

    Battery and Weight

    Battery life is rated at 12 hours of continuous use. The device
    weighs 180 grams.

    Connectivity

    Supports Wi-Fi 6, Bluetooth 5.3, and USB-C for charging and data
    transfer.
  TEXT
}

seed_documents.each do |title, content|
  document = organization.documents.find_by(title: title)
  document ||= organization.documents.create!(
    title: title,
    file: {
      io: StringIO.new(content),
      filename: "#{title.parameterize}.txt",
      content_type: "text/plain"
    }
  )

  # Run inline rather than relying on the enqueued background job's timing -
  # seeds should finish with real chunks/embeddings present, deterministically.
  DocumentProcessingJob.perform_now(document)

  puts "Seeded ##{document.id} #{title} - #{document.chunks.count} chunks"
end
