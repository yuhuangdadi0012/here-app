import './globals.css';
import type { Metadata } from 'next';
import { Noto_Sans_SC } from 'next/font/google';

const notoSansSc = Noto_Sans_SC({
  subsets: ['latin'],
  weight: ['400', '500', '700']
});

export const metadata: Metadata = {
  title: 'Here Admin',
  description: 'Moderation and operations console for Here'
};

export default function RootLayout({
  children
}: Readonly<{
  children: React.ReactNode;
}>) {
  return (
    <html lang="zh-CN">
      <body className={notoSansSc.className}>{children}</body>
    </html>
  );
}

