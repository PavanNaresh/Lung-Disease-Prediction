% enhanceXray.m
% ENHANCEXRAY  Chest X-ray enhancement.
% Use the SAME enhancement steps for training and inference.
%
% Usage:
%   out = enhanceXray(img)                 -> 224x224x3 uint8 (model input)
%   out = enhanceXray(img, [320 320])     -> 320x320x3 uint8
%   out = enhanceXray(img, 'original')    -> original HxWx3 uint8 (display)
%
% The output is always an opaque RGB image (no alpha/transparency channel).

function out = enhanceXray(img, outSize)

    % Keep the original dimensions before trimming for display-size output.
    originalHeight = size(img, 1);
    originalWidth  = size(img, 2);

    if nargin < 2 || isempty(outSize)
        outSize = [224 224];
    elseif (ischar(outSize) || isstring(outSize)) && strcmpi(string(outSize), "original")
        outSize = [originalHeight originalWidth];
    end

    % Validate requested output dimensions.
    validateattributes(outSize, {'numeric'}, ...
        {'vector', 'numel', 2, 'positive', 'finite', 'integer'}, ...
        mfilename, 'outSize');
    outSize = double(reshape(outSize, 1, 2));

    % 1. Grayscale + normalize to 8-bit (handles 8/16-bit images).
    if ndims(img) == 3
        if size(img, 3) >= 3
            img = rgb2gray(img(:, :, 1:3));
        else
            img = img(:, :, 1);
        end
    end
    img = im2uint8(mat2gray(double(img)));

    % 2. Trim 3% border (removes text markers / black frames).
    [h, w] = size(img);
    r = round(0.03 * h);
    c = round(0.03 * w);

    % Ensure the crop does not create an empty image.
    r = min(r, floor((h - 1) / 2));
    c = min(c, floor((w - 1) / 2));
    img = img(r + 1 : h - r, c + 1 : w - c);

    % 3. Denoise (light, keeps edges).
    img = medfilt2(img, [3 3]);

    % 4. Contrast stretch (clip 1% extremes) + CLAHE.
    img = imadjust(img, stretchlim(img, [0.01 0.99]));
    img = adapthisteq(img, 'ClipLimit', 0.01, ...
        'NumTiles', [8 8], 'Distribution', 'rayleigh');

    % 5. Mild sharpening.
    img = imsharpen(img, 'Radius', 1, 'Amount', 0.6);

    % 6. Resize and replicate to 3 channels (pretrained nets expect RGB).
    img = imresize(img, outSize);
    out = cat(3, img, img, img);

    % Explicitly return uint8 RGB data with no alpha channel.
    out = uint8(out);
end