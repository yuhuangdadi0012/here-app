export default function HomePage() {
  return (
    <main className="page-shell">
      <section className="hero-card">
        <p className="eyebrow">Here Admin</p>
        <h1>内容审核与地点治理后台</h1>
        <p className="body-copy">
          第一阶段先覆盖待审核内容、举报处理、用户管理和地点管理四个运营入口。
        </p>
      </section>
      <section className="panel-grid">
        <article className="panel">
          <h2>待审核内容</h2>
          <p>照片、视频发布后默认进入 pending_review。</p>
        </article>
        <article className="panel">
          <h2>举报中心</h2>
          <p>支持用户举报、地点举报和自动隐藏升级流程。</p>
        </article>
        <article className="panel">
          <h2>用户管理</h2>
          <p>支持封禁、限制私信和查看风险账号状态。</p>
        </article>
        <article className="panel">
          <h2>地点管理</h2>
          <p>标记敏感地点，控制公开粒度和推荐资格。</p>
        </article>
      </section>
    </main>
  );
}

