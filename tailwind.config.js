/** @type {import('tailwindcss').Config} */
export default {
  content: ['./index.html', './*.{ts,tsx}', './*.html'],
  theme: {
    extend: {
      colors: {
        navy: '#101d36',
        ink: '#1b2942',
        muted: '#718096',
        canvas: '#f4f6fa',
        line: '#e8edf4',
        accent: '#3157d5'
      }
    }
  },
  plugins: []
};
