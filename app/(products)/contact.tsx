import { Submit } from './submit'
import { topics } from '@/lib/app-pages/content'
import { MAX_EMAIL_LENGTH } from '@/lib/security/email'
import { sendRequest } from './actions'

const feedback = {
  invalid:
    'Check the email, select a topic and enter 10 to 3,000 characters in your message.',
  limited: 'Too many attempts. Please try again in an hour.',
  error: 'Your request could not be saved. Please try again later.',
  sent: 'Your request is in our support inbox. We’ll use your email for any follow-up.',
  idle: '',
}
export function Contact({ slug, result }: { slug: string; result?: string }) {
  const state =
    result && Object.hasOwn(feedback, result)
      ? (result as keyof typeof feedback)
      : 'idle'
  return (
    <section id="contact">
      <h2>Contact support</h2>
      <p role={state === 'sent' ? 'status' : 'alert'}>{feedback[state]}</p>
      {state !== 'sent' && (
        <form action={sendRequest.bind(null, slug)}>
          <p>
            We store your email, topic and message in a private Beyond Every Art
            inbox to handle your request. Please leave out passwords, payment
            details and sensitive information.
          </p>
          <label>
            Reply email
            <input
              name="email"
              autoComplete="email"
              type="email"
              maxLength={MAX_EMAIL_LENGTH}
              required
            />
          </label>
          <label>
            Topic
            <select name="topic" required>
              <option value="">Choose a topic</option>
              {topics.map((topic) => (
                <option key={topic}>{topic}</option>
              ))}
            </select>
          </label>
          <label hidden>
            Leave blank
            <input
              type="text"
              name="website"
              autoComplete="off"
              tabIndex={-1}
            />
          </label>
          <label>
            Message (10–3,000 characters)
            <textarea
              name="message"
              minLength={10}
              maxLength={3000}
              rows={6}
              required
            />
          </label>
          <Submit />
        </form>
      )}
    </section>
  )
}
