// alexa/tools/setup.mjs writes the real secrets.js next to this file.
// Never commit secrets.js: the repo is public.
module.exports = {
  relayURL: 'https://steveburlison.com/dtn-relay/',
  token: 'made-by-setup',
  key: 'made-by-setup (32 random bytes, base64)',
};
