'use client';

import { FormEvent, useEffect, useState } from 'react';

const API_URL = process.env.NEXT_PUBLIC_API_BASE_URL ?? 'http://127.0.0.1:3001/api';
const MEDIA_URL = API_URL.replace(/\/api\/?$/, '');

type PendingPost = {
  id: string;
  description: string | null;
  createdAt: string;
  user: { nickname: string };
  place: { name: string; city: string | null } | null;
  mediaAssets: Array<{ id: string; originalUrl: string | null }>;
};

export default function HomePage() {
  const [token, setToken] = useState('');
  const [email, setEmail] = useState('admin@here.local');
  const [password, setPassword] = useState('');
  const [posts, setPosts] = useState<PendingPost[]>([]);
  const [error, setError] = useState('');
  const [busy, setBusy] = useState(false);

  useEffect(() => {
    const savedToken = sessionStorage.getItem('here-admin-token');
    if (savedToken) setToken(savedToken);
  }, []);

  useEffect(() => {
    if (token) void loadPending(token);
  }, [token]);

  async function login(event: FormEvent) {
    event.preventDefault();
    setBusy(true);
    setError('');
    try {
      const response = await fetch(`${API_URL}/auth/login`, {
        method: 'POST',
        headers: { 'content-type': 'application/json' },
        body: JSON.stringify({ email, password })
      });
      const body = await response.json();
      if (!response.ok) throw new Error(body.message ?? '登录失败');
      sessionStorage.setItem('here-admin-token', body.accessToken);
      setToken(body.accessToken);
    } catch (loginError) {
      setError(loginError instanceof Error ? loginError.message : '登录失败');
    } finally {
      setBusy(false);
    }
  }

  async function loadPending(accessToken: string) {
    setBusy(true);
    setError('');
    try {
      const response = await fetch(`${API_URL}/admin/posts/pending`, {
        headers: { authorization: `Bearer ${accessToken}` }
      });
      const body = await response.json();
      if (!response.ok) throw new Error(body.message ?? '无法读取待审内容');
      setPosts(body.items);
    } catch (loadError) {
      setError(loadError instanceof Error ? loadError.message : '无法读取待审内容');
    } finally {
      setBusy(false);
    }
  }

  async function moderate(postId: string, action: 'approve' | 'reject') {
    setBusy(true);
    setError('');
    try {
      const response = await fetch(`${API_URL}/admin/posts/${postId}/${action}`, {
        method: 'POST',
        headers: { authorization: `Bearer ${token}` }
      });
      const body = await response.json();
      if (!response.ok) throw new Error(body.message ?? '审核操作失败');
      setPosts((current) => current.filter((post) => post.id !== postId));
    } catch (moderationError) {
      setError(moderationError instanceof Error ? moderationError.message : '审核操作失败');
    } finally {
      setBusy(false);
    }
  }

  function logout() {
    sessionStorage.removeItem('here-admin-token');
    setToken('');
    setPosts([]);
  }

  if (!token) {
    return (
      <main className="login-shell">
        <section className="login-card">
          <p className="eyebrow">Here Trust & Safety</p>
          <h1>守住真实，也守住边界。</h1>
          <p className="body-copy">管理员账号由服务端白名单控制。登录后可处理公开内容审核。</p>
          <form onSubmit={login} className="login-form">
            <label>管理员邮箱<input value={email} onChange={(event) => setEmail(event.target.value)} type="email" required /></label>
            <label>密码<input value={password} onChange={(event) => setPassword(event.target.value)} type="password" required /></label>
            {error && <p className="error-message">{error}</p>}
            <button disabled={busy}>{busy ? '正在验证…' : '进入审核台'}</button>
          </form>
        </section>
      </main>
    );
  }

  return (
    <main className="page-shell">
      <header className="admin-header">
        <div><p className="eyebrow">Here Admin</p><h1>公开内容审核</h1></div>
        <div className="header-actions">
          <span>{posts.length} 条待处理</span>
          <button className="secondary-button" onClick={() => void loadPending(token)}>刷新</button>
          <button className="secondary-button" onClick={logout}>退出</button>
        </div>
      </header>

      {error && <p className="error-message banner">{error}</p>}
      {busy && <div className="progress-bar" />}

      {posts.length === 0 && !busy ? (
        <section className="empty-state"><span>✓</span><h2>审核队列已清空</h2><p>新的公开内容会自动出现在这里。</p></section>
      ) : (
        <section className="review-grid">
          {posts.map((post) => (
            <article className="review-card" key={post.id}>
              {post.mediaAssets[0]?.originalUrl ? (
                <img src={`${MEDIA_URL}${post.mediaAssets[0].originalUrl}`} alt="待审核用户内容" />
              ) : <div className="image-placeholder">无预览</div>}
              <div className="review-content">
                <p className="place-tag">⌖ {post.place?.name ?? '未知地点'} · {post.place?.city ?? '中国'}</p>
                <h2>{post.description || '用户未填写描述'}</h2>
                <p className="meta">发布者：{post.user.nickname} · {new Date(post.createdAt).toLocaleString('zh-CN')}</p>
                <div className="review-actions">
                  <button className="approve" disabled={busy} onClick={() => void moderate(post.id, 'approve')}>批准公开</button>
                  <button className="reject" disabled={busy} onClick={() => void moderate(post.id, 'reject')}>拒绝</button>
                </div>
              </div>
            </article>
          ))}
        </section>
      )}
    </main>
  );
}
