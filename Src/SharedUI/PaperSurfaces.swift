// -------------------------------------------------------------------------------------------------
// @file       PaperSurfaces.swift
// @brief      Shared decorative Today paper and panel surfaces
// @details    Keeps texture and readable panel backgrounds independent of content state and hit
//             testing
//
// -------------------------------------------------------------------------------------------------
import AVFoundation
import PhotosUI
import Speech
import SwiftUI


///
/// Card shelf edge fade
///
/// @section    Purpose
///     Softens the edges of a horizontal card shelf beyond its resting content margins
///
struct CardShelfEdgeFade: ViewModifier
{
    static let edgeWidth: CGFloat = 16          /* Width of each fade */

    ///
    /// @fcn        CardShelfEdgeFade.body(content:)
    /// @brief      Compose the decorated content and its interaction controls
    /// @details    Builds the modifier surface from its current state and forwards actions to the
    ///             owner
    ///
    /// @param[in]  content  Original view receiving the modifier
    ///
    /// @return     (some View) view displaying the current content and controls
    ///
    func body(content: Content) -> some View
    {
        content
        .contentMargins(.horizontal, Self.edgeWidth, for: .scrollContent)
        .mask
        {
            GeometryReader
            {
                geometry in
                let fade = min(Self.edgeWidth / max(geometry.size.width, 1), 0.5)       /* Fraction of shelf width per edge */

                LinearGradient(
                    stops: [
                        .init(color: .clear, location: 0),
                        .init(color: .white, location: fade),
                        .init(color: .white, location: 1 - fade),
                        .init(color: .clear, location: 1)
                    ],
                    startPoint: .leading,
                    endPoint: .trailing
                )
            }
        }
        .padding(.horizontal, -Self.edgeWidth)
    }
}


///
/// Draws the shared paper texture behind Today surfaces
///
/// @section    Purpose
///     Keep the decorative background consistent and noninteractive
///
struct TodayPaperBackground: View
{
    ///
    /// @fcn        TodayPaperBackground.body
    /// @brief      Fill the available surface with the shared Today paper texture
    /// @details    Scales and clips the image to geometry, extends through safe areas, and excludes
    ///             decoration from accessibility and hit testing
    ///
    /// @return     (some View) noninteractive full-surface background
    ///
    /// @post       Rendering does not affect app or navigation state
    ///
    var body: some View         /* Today Paper Background layout                      */
    {                           /* Noninteractive paper texture behind Today surfaces */
        GeometryReader
        {
            geometry in
            Image("TodayPaper")
            .resizable()
            .scaledToFill()
            .frame(width: geometry.size.width, height: geometry.size.height)
            .clipped()
        }

        .ignoresSafeArea()
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }
}


///
/// Gives Today sections a readable raised surface over the full-screen paper texture
///
/// @section    Purpose
///     Apply one consistent panel treatment without intercepting content interaction
///
struct TodayPanelSurface: ViewModifier
{
    var backgroundOpacity: Double = 1           /* Background opacity */


    ///
    /// @fcn        TodayPanelSurface.body(content:)
    /// @brief      Give Today content a padded raised material surface
    /// @details    Adds a rounded material background, light outline, and shadow; decorative layers
    ///             do not intercept the content's interactions
    ///
    /// @param[in]  content  Section content to decorate
    ///
    /// @return     (some View) padded content with the shared panel treatment
    ///
    /// @post       Content behavior and model state remain unchanged
    ///
    func body(content: Content) -> some View
    {
        content
        .padding(16)
        .background
        {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
            .fill(.regularMaterial)
            .opacity(backgroundOpacity)
            .allowsHitTesting(false)
        }
        .overlay
        {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
            .strokeBorder(Color.white.opacity(0.68), lineWidth: 1)
            .allowsHitTesting(false)
        }

        .shadow(color: Color.black.opacity(0.10), radius: 12, x: 0, y: 5)
    }
}
