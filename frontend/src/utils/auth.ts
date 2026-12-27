import { type AuthInfo, isValidAuthInfo } from '@/types/authInfo'

import { useAuth } from '@/stores/auth'
import { authClient } from '@/utils/authClient'
import { AxiosError } from 'axios'

const LOCAL_STORAGE_AUTH_KEY = 'jt-auth-info'

const saveAuthInfo = (authInfo: AuthInfo) => {
  localStorage.setItem(LOCAL_STORAGE_AUTH_KEY, JSON.stringify(authInfo))
}

export const getAuthInfo = (): AuthInfo | undefined => {
  const authInfoStr = localStorage.getItem(LOCAL_STORAGE_AUTH_KEY)
  if (!authInfoStr) return undefined

  const authInfo: unknown = JSON.parse(authInfoStr)

  if (isValidAuthInfo(authInfo)) return authInfo as AuthInfo
  else return undefined
}

const deleteAuthInfo = () => {
  localStorage.removeItem(LOCAL_STORAGE_AUTH_KEY)
}

export const signUp = async (email: string, password: string) => {
  try {
    const res = await authClient.post('', {
      email,
      password
    })

    const authInfo = {
      uid: res.headers.uid,
      'access-token': res.headers['access-token'],
      client: res.headers.client,
      expiry: res.headers.expiry
    }

    saveAuthInfo(authInfo)
  } catch (e: unknown) {
    if (e instanceof AxiosError)
      throw new Error(e.response?.data.errors.full_messages, { cause: e })
    else throw new Error('Unknown error', { cause: e })
  }
}

export const signIn = async (email: string, password: string) => {
  try {
    const res = await authClient.post('/sign_in', {
      email,
      password
    })

    const authInfo = {
      uid: res.headers.uid,
      'access-token': res.headers['access-token'],
      client: res.headers.client,
      expiry: res.headers.expiry
    }

    saveAuthInfo(authInfo)
  } catch (e: unknown) {
    if (e instanceof AxiosError) throw new Error(e.response?.data.errors, { cause: e })
    else throw new Error('Unknown error', { cause: e })
  }
}

export const signOut = async () => {
  const authInfo = getAuthInfo()
  if (!authInfo) return

  // 認証の cookie は HttpOnly で JS から消せず、サーバーの sign_out でだけ無効になる。
  // 失敗したときは、動画ファイルを開けるままログアウトしたように見せないため、ログイン状態を残す
  try {
    await authClient.delete('/sign_out', { headers: authInfo })
  } catch (e: unknown) {
    if (!(e instanceof AxiosError)) throw new Error('Unknown error', { cause: e })
    // 404 はサーバー側でトークンがすでに無効なので、成功と同じ扱いにする
    if (e.response?.status !== 404) throw new Error(e.response?.data.errors, { cause: e })
  }

  deleteAuthInfo()
  useAuth().$reset()
}

export const checkSignIn = async (): Promise<Boolean> => {
  const { setIsSignIn } = useAuth()
  const authInfo = getAuthInfo()

  let isSignIn = false
  if (authInfo) {
    try {
      const res = await authClient.get('/validate_token', { params: authInfo })
      isSignIn = res.data.success
    } catch {
      isSignIn = false
    }
  }

  setIsSignIn(isSignIn)
  return isSignIn
}
