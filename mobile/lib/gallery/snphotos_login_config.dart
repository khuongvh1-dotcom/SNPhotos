const snphotosServerUrl = String.fromEnvironment(
  'SNPHOTOS_SERVER_URL',
  defaultValue: 'https://staging.snphotos.songngocict.com',
);

const snphotosAuthOrigin = String.fromEnvironment(
  'SNPHOTOS_AUTH_ORIGIN',
  defaultValue: 'https://auth-staging.songngocict.com',
);

enum SnphotosSocialProvider { google, apple }
