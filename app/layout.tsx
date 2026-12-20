import { Analytics } from "@vercel/analytics/next";
import type { Metadata } from "next";
import "./globals.css";

export const metadata: Metadata = {
  title: "할일배달부 | 미루던일, 늦지않게, 정시배달",
  description:
    "음식 대신 할 일을 정시에 배달해 드려요. 하던 일을 제시간에 멈추도록 돕는 Mac 메뉴바 앱이에요.",
};

export default function RootLayout({ children }: LayoutProps<"/">) {
  return (
    <html lang="ko" data-scroll-behavior="smooth" className="antialiased">
      <body>
        {children}
        {/* 방문자 수를 센다. 숫자는 Vercel의 Analytics 화면에서 본다. */}
        <Analytics />
      </body>
    </html>
  );
}
