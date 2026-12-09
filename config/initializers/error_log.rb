# Problems pages and jobs could not handle are kept in the app (AppError),
# so the Chairman and Secretary see them without anyone reading the logs.
Rails.application.config.after_initialize do
  Rails.error.subscribe(AppError::Subscriber.new)
end
