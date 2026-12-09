# Receives errors from Rails' error reporter (pages and background jobs
# report what they could not handle) and records the ones that broke
# something. Errors that only mean "not found" or "bad request" are left
# out: those are a mistyped address, not a problem in the app.
class AppError::Subscriber
  def report(error, handled:, severity:, context:, source: nil)
    return if handled || severity != :error
    return if ActionDispatch::ExceptionWrapper.status_code_for_exception(error.class.name) < 500

    AppError.record(error, source: source)
  end
end
