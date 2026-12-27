import { AxiosError, type AxiosResponse } from 'axios'
import { createPinia, setActivePinia } from 'pinia'
import { beforeEach, describe, expect, it, vi } from 'vitest'

import { useAuth } from '@/stores/auth'
import { signOut } from '@/utils/auth'
import { authClient } from '@/utils/authClient'

const STORAGE_KEY = 'jt-auth-info'

const authInfo = {
  uid: 'user@example.com',
  'access-token': 'token',
  client: 'client',
  expiry: '1234567890'
}

const responseError = (status: number) =>
  new AxiosError('Request failed', 'ERR_BAD_RESPONSE', undefined, undefined, {
    status,
    data: {}
  } as AxiosResponse)

describe('signOut', () => {
  beforeEach(() => {
    vi.restoreAllMocks()
    localStorage.clear()
    setActivePinia(createPinia())
  })

  describe('authInfo がある場合', () => {
    beforeEach(() => {
      localStorage.setItem(STORAGE_KEY, JSON.stringify(authInfo))
      useAuth().setIsSignIn(true)
    })

    it('成功すると localStorage の認証情報と store を消す', async () => {
      const deleteSpy = vi.spyOn(authClient, 'delete').mockResolvedValue({})

      await signOut()

      expect(deleteSpy).toHaveBeenCalledWith('/sign_out', { headers: authInfo })
      expect(localStorage.getItem(STORAGE_KEY)).toBeNull()
      expect(useAuth().isSignIn).toBe(false)
    })

    it('404 の場合も認証情報と store を消す', async () => {
      vi.spyOn(authClient, 'delete').mockRejectedValue(responseError(404))

      await expect(signOut()).resolves.toBeUndefined()

      expect(localStorage.getItem(STORAGE_KEY)).toBeNull()
      expect(useAuth().isSignIn).toBe(false)
    })

    it('ネットワークエラーの場合はログイン状態を残して reject する', async () => {
      vi.spyOn(authClient, 'delete').mockRejectedValue(
        new AxiosError('Network Error', 'ERR_NETWORK')
      )

      await expect(signOut()).rejects.toThrow(Error)

      expect(localStorage.getItem(STORAGE_KEY)).toBe(JSON.stringify(authInfo))
      expect(useAuth().isSignIn).toBe(true)
    })

    it('500 の場合はログイン状態を残して reject する', async () => {
      vi.spyOn(authClient, 'delete').mockRejectedValue(responseError(500))

      await expect(signOut()).rejects.toThrow(Error)

      expect(localStorage.getItem(STORAGE_KEY)).toBe(JSON.stringify(authInfo))
      expect(useAuth().isSignIn).toBe(true)
    })
  })

  describe('authInfo が無い場合', () => {
    it('通信しない', async () => {
      const deleteSpy = vi.spyOn(authClient, 'delete')

      await signOut()

      expect(deleteSpy).not.toHaveBeenCalled()
    })
  })
})
