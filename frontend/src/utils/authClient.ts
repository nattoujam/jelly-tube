import axios from 'axios'

export const authClient = axios.create({
  baseURL: import.meta.env.VITE_BACKEND_AUTHORIZATION_ENDPOINT,
  headers: {
    'Content-Type': 'application/json',
    'X-Requested-with': 'XMLHttpRequest'
  },
  responseType: 'json',
  // port の違う backend が返す cookie をブラウザに保存させるため。
  // この cookie は、<video> や <img>、Jobs のリンクの認証に使う
  withCredentials: true
})
